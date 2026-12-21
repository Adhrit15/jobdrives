package com.jobdrive.gdrive;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

import javax.crypto.Cipher;
import javax.crypto.Mac;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.util.StringUtils;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.company.StaffAccess;
import com.jobdrive.config.PlatformProperties;
import com.jobdrive.cv.CvStorage;
import com.jobdrive.user.MeResponse.Membership;

/**
 * A copy of every CV a candidate shares with a company, in that company's Google Drive (D-76).
 * A company admin connects the company's Google account once; the app then creates a "JobDrives
 * CVs" folder there and uploads each applicant's CV in the background, retrying on failure. With
 * the drive.file permission the app can only see the files it created, nothing else in that Drive.
 */
@Service
public class DriveConnectorService {

	private static final Logger log = LoggerFactory.getLogger(DriveConnectorService.class);
	private static final int MAX_ATTEMPTS = 8;
	private static final String CALLBACK = "/api/v1/integrations/google-drive/callback";

	private final JdbcClient jdbc;
	private final GoogleDriveClient google;
	private final PlatformProperties platform;
	private final StaffAccess access;
	private final CvStorage storage;
	private final AuditService audit;
	private final TransactionTemplate tx;
	private final Clock clock;
	private final SecureRandom random = new SecureRandom();
	/** Access tokens last an hour; keep one per company instead of refreshing for every file. */
	private final Map<UUID, Cached> accessTokens = new ConcurrentHashMap<>();

	private record Cached(String token, Instant until) {
	}

	DriveConnectorService(JdbcClient jdbc, GoogleDriveClient google, PlatformProperties platform, StaffAccess access,
			CvStorage storage, AuditService audit, TransactionTemplate tx, Clock clock) {
		this.jdbc = jdbc;
		this.google = google;
		this.platform = platform;
		this.access = access;
		this.storage = storage;
		this.audit = audit;
		this.tx = tx;
		this.clock = clock;
	}

	public record Status(boolean available, boolean connected, String account, String folderUrl, Instant connectedAt,
			int copied, int waiting, int failed, String lastError) {
	}

	@Transactional(readOnly = true)
	public Status status(UUID userId) {
		UUID company = access.activeCompanyOf(userId);
		record Row(String driveAccount, String driveFolderUrl, Timestamp driveConnectedAt, String driveFolderId) {
		}
		Row r = jdbc.sql("select drive_account, drive_folder_url, drive_connected_at, drive_folder_id from companies where id = :c")
			.param("c", company).query(Row.class).single();
		record Counts(int done, int pending, int failed) {
		}
		Counts c = jdbc.sql("""
				select count(*) filter (where status = 'DONE') as done, count(*) filter (where status = 'PENDING') as pending,
				       count(*) filter (where status = 'FAILED') as failed
				from cv_exports where company_id = :c
				""").param("c", company).query(Counts.class).single();
		String lastError = jdbc.sql("""
				select last_error from cv_exports where company_id = :c and last_error is not null
				order by coalesce(done_at, next_try_at) desc limit 1
				""").param("c", company).query(String.class).optional().orElse(null);
		return new Status(platform.google().driveEnabled() && StringUtils.hasText(platform.connectorKey()),
				r.driveFolderId() != null, r.driveAccount(), r.driveFolderUrl(),
				r.driveConnectedAt() == null ? null : r.driveConnectedAt().toInstant(), c.done(), c.pending(), c.failed(),
				lastError);
	}

	/** The Google consent page for a company admin. */
	public String connectUrl(UUID userId, String baseUrl) {
		UUID company = adminCompany(userId);
		requireAvailable();
		long expires = clock.instant().plus(Duration.ofMinutes(15)).getEpochSecond();
		String payload = company + ":" + userId + ":" + expires;
		String state = Base64.getUrlEncoder().withoutPadding().encodeToString(payload.getBytes(StandardCharsets.UTF_8))
				+ "." + sign(payload);
		return google.consentUrl(state, base(baseUrl) + CALLBACK);
	}

	/** Google sent the admin back. Returns where the app should open next. */
	public String callback(String code, String state, String error, String baseUrl) {
		String app = base(baseUrl) + "/#/recruiter/company";
		if (StringUtils.hasText(error) || !StringUtils.hasText(code) || !StringUtils.hasText(state)) {
			return app + "?drive=cancelled";
		}
		String[] parts = state.split("\\.");
		String payload = parts.length == 2 ? new String(Base64.getUrlDecoder().decode(parts[0]), StandardCharsets.UTF_8) : "";
		String[] p = payload.split(":");
		if (parts.length != 2 || p.length != 3 || !MessageDigest.isEqual(sign(payload).getBytes(StandardCharsets.US_ASCII),
				parts[1].getBytes(StandardCharsets.US_ASCII)) || Long.parseLong(p[2]) < clock.instant().getEpochSecond()) {
			return app + "?drive=expired";
		}
		UUID company = UUID.fromString(p[0]);
		UUID userId = UUID.fromString(p[1]);
		try {
			if (!company.equals(adminCompany(userId))) {
				return app + "?drive=denied";
			}
			GoogleDriveClient.Tokens t = google.exchange(code, base(baseUrl) + CALLBACK);
			String name = jdbc.sql("select name from companies where id = :c").param("c", company).query(String.class).single();
			GoogleDriveClient.Folder folder = google.createFolder(t.accessToken(), "JobDrives CVs - " + name);
			tx.executeWithoutResult(s -> {
				jdbc.sql("""
						update companies set drive_folder_id = :f, drive_folder_url = :u, drive_token_enc = :t,
						       drive_account = :a, drive_connected_at = :now, updated_at = :now where id = :c
						""")
					.param("f", folder.id()).param("u", folder.url()).param("t", encrypt(t.refreshToken()))
					.param("a", t.email()).param("now", Timestamp.from(clock.instant())).param("c", company).update();
				// Retry anything that failed under an earlier connection.
				jdbc.sql("update cv_exports set status = 'PENDING', attempts = 0, next_try_at = :now where company_id = :c and status = 'FAILED'")
					.param("now", Timestamp.from(clock.instant())).param("c", company).update();
				audit.record(new Actor(userId, "RECRUITER"), "DRIVE_CONNECTED", "COMPANY", company, null,
						Map.of("account", t.email() == null ? "" : t.email()));
			});
			accessTokens.put(company, new Cached(t.accessToken(), clock.instant().plus(Duration.ofMinutes(50))));
			return app + "?drive=connected";
		}
		catch (GoogleDriveClient.DriveException | ApiException e) {
			log.warn("Google Drive connection for company {} failed: {}", company, e.getMessage());
			return app + "?drive=failed";
		}
	}

	@Transactional
	public Status disconnect(UUID userId) {
		UUID company = adminCompany(userId);
		String enc = jdbc.sql("select drive_token_enc from companies where id = :c").param("c", company)
			.query(String.class).optional().orElse(null);
		jdbc.sql("""
				update companies set drive_folder_id = null, drive_folder_url = null, drive_token_enc = null,
				       drive_account = null, drive_connected_at = null, updated_at = :now where id = :c
				""").param("now", Timestamp.from(clock.instant())).param("c", company).update();
		jdbc.sql("update cv_exports set status = 'SKIPPED', last_error = 'Drive disconnected' where company_id = :c and status = 'PENDING'")
			.param("c", company).update();
		accessTokens.remove(company);
		audit.record(new Actor(userId, "RECRUITER"), "DRIVE_DISCONNECTED", "COMPANY", company, null, Map.of());
		if (enc != null) {
			try {
				google.revoke(decrypt(enc));
			}
			catch (RuntimeException e) {
				log.info("Revoking the Drive token of company {} failed: {}", company, e.getMessage());
			}
		}
		return status(userId);
	}

	/** Queues CVs of everyone who applied before the Drive was connected. */
	@Transactional
	public Status copyEarlier(UUID userId) {
		UUID company = adminCompany(userId);
		jdbc.sql("""
				insert into cv_exports (id, company_id, enrollment_id, created_at, next_try_at)
				select gen_random_uuid(), :c, e.id, :now, :now
				from enrollments e join drives d on d.id = e.drive_id
				join cv_documents cv on cv.seeker_id = e.seeker_id
				where d.company_id = :c
				on conflict (enrollment_id) do nothing
				""").param("c", company).param("now", Timestamp.from(clock.instant())).update();
		return status(userId);
	}

	/** Uploads waiting CVs, a few at a time. */
	@Scheduled(fixedDelayString = "${jobdrive.drive-export-delay:60s}", initialDelayString = "30s")
	public void exportDue() {
		if (!platform.google().driveEnabled() || !StringUtils.hasText(platform.connectorKey())) {
			return;
		}
		for (int i = 0; i < 20; i++) {
			if (!Boolean.TRUE.equals(tx.execute(s -> exportOne()))) {
				return;
			}
		}
	}

	private record Job(UUID id, UUID companyId, int attempts, String folderId, String tokenEnc, String storageKey,
			String fileName, String mime, String fullName, String roleName, String title, Timestamp startsAt,
			String email) {
	}

	/** One CV, in its own transaction. Returns false when nothing is due. */
	private boolean exportOne() {
		Instant now = clock.instant();
		List<Job> due = jdbc.sql("""
				select x.id, x.company_id, x.attempts, c.drive_folder_id as folder_id, c.drive_token_enc as token_enc,
				       cv.storage_key, cv.file_name, cv.mime, p.full_name, r.name as role_name, d.title, d.starts_at,
				       u.email
				from cv_exports x
				join companies c on c.id = x.company_id
				join enrollments e on e.id = x.enrollment_id
				join drives d on d.id = e.drive_id
				join drive_roles r on r.id = e.role_id
				left join users u on u.id = e.seeker_id
				left join seeker_profiles p on p.user_id = e.seeker_id
				left join cv_documents cv on cv.seeker_id = e.seeker_id
				where x.status = 'PENDING' and x.next_try_at <= :now
				order by x.next_try_at
				limit 1
				for update of x skip locked
				""").param("now", Timestamp.from(now)).query(Job.class).list();
		if (due.isEmpty()) {
			return false;
		}
		Job j = due.getFirst();
		if (j.folderId() == null || j.tokenEnc() == null || j.storageKey() == null) {
			finish(j.id(), "SKIPPED", null, j.folderId() == null ? "Drive not connected" : "No CV any more");
			return true;
		}
		try {
			String token = accessToken(j.companyId(), j.tokenEnc());
			String day = j.startsAt().toInstant().atZone(ZoneId.of("Asia/Kolkata")).toLocalDate().toString();
			String ext = j.fileName().contains(".") ? j.fileName().substring(j.fileName().lastIndexOf('.')) : "";
			String name = safe(j.fullName()) + " - " + safe(j.roleName()) + " - " + safe(j.title()) + " - " + day + ext;
			String description = "Applied for " + j.roleName() + " at " + j.title() + " on " + day + ". Email: "
					+ (j.email() == null ? "-" : j.email()) + ". Copied by JobDrives.";
			String fileId = google.upload(token, j.folderId(), name, j.mime(), storage.get(j.storageKey()), description);
			finish(j.id(), "DONE", fileId, null);
		}
		catch (GoogleDriveClient.DriveException e) {
			if (e.isAuthFailed()) {
				accessTokens.remove(j.companyId());
			}
			int attempts = j.attempts() + 1;
			String message = e.isAuthFailed() ? "Google Drive access was removed. Connect it again." : e.getMessage();
			if (attempts >= MAX_ATTEMPTS) {
				finish(j.id(), "FAILED", null, message);
			}
			else {
				jdbc.sql("update cv_exports set attempts = :a, last_error = :e, next_try_at = :next where id = :id")
					.param("a", attempts).param("e", clip(message))
					.param("next", Timestamp.from(clock.instant().plus(Duration.ofMinutes(1L << attempts))))
					.param("id", j.id()).update();
			}
		}
		catch (RuntimeException e) {
			log.warn("CV copy {} failed: {}", j.id(), e.toString());
			finish(j.id(), "FAILED", null, "Unexpected error: " + e.getClass().getSimpleName());
		}
		return true;
	}

	private void finish(UUID id, String status, String fileId, String error) {
		jdbc.sql("update cv_exports set status = :s, drive_file_id = :f, last_error = :e, done_at = :now where id = :id")
			.param("s", status).param("f", fileId).param("e", clip(error)).param("now", Timestamp.from(clock.instant()))
			.param("id", id).update();
	}

	private String accessToken(UUID company, String tokenEnc) {
		Cached c = accessTokens.get(company);
		if (c != null && c.until().isAfter(clock.instant())) {
			return c.token();
		}
		String t = google.accessToken(decrypt(tokenEnc));
		accessTokens.put(company, new Cached(t, clock.instant().plus(Duration.ofMinutes(50))));
		return t;
	}

	private UUID adminCompany(UUID userId) {
		UUID company = access.activeCompanyOf(userId);
		Membership m = access.membership(userId);
		if (!m.companyAdmin()) {
			throw new ApiException(HttpStatus.FORBIDDEN, "NOT_COMPANY_ADMIN", "Only your company's admins can do this.");
		}
		return company;
	}

	private void requireAvailable() {
		if (!platform.google().driveEnabled() || !StringUtils.hasText(platform.connectorKey())) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "DRIVE_UNAVAILABLE",
					"Google Drive isn't set up on this site yet. The site admin adds the Google settings first.");
		}
	}

	private String base(String requestBase) {
		String configured = platform.publicUrl();
		return (StringUtils.hasText(configured) ? configured : requestBase).replaceAll("/+$", "");
	}

	// ---------- crypto: refresh tokens are encrypted at rest; the consent state is signed ----------

	private byte[] key(String purpose) {
		try {
			return MessageDigest.getInstance("SHA-256")
				.digest((purpose + ":" + platform.connectorKey()).getBytes(StandardCharsets.UTF_8));
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

	private String sign(String payload) {
		try {
			Mac mac = Mac.getInstance("HmacSHA256");
			mac.init(new SecretKeySpec(key("drive-state"), "HmacSHA256"));
			return HexFormat.of().formatHex(mac.doFinal(payload.getBytes(StandardCharsets.UTF_8)));
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

	String encrypt(String plain) {
		try {
			byte[] iv = new byte[12];
			random.nextBytes(iv);
			Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
			c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key("drive-token"), "AES"), new GCMParameterSpec(128, iv));
			byte[] ct = c.doFinal(plain.getBytes(StandardCharsets.UTF_8));
			byte[] out = new byte[iv.length + ct.length];
			System.arraycopy(iv, 0, out, 0, iv.length);
			System.arraycopy(ct, 0, out, iv.length, ct.length);
			return Base64.getEncoder().encodeToString(out);
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

	String decrypt(String enc) {
		try {
			byte[] all = Base64.getDecoder().decode(enc);
			Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
			c.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key("drive-token"), "AES"), new GCMParameterSpec(128, all, 0, 12));
			return new String(c.doFinal(all, 12, all.length - 12), StandardCharsets.UTF_8);
		}
		catch (GeneralSecurityException e) {
			throw new GoogleDriveClient.DriveException("Stored Drive access can't be read (the key changed). Connect again.", true);
		}
	}

	private static String safe(String s) {
		return s == null ? "Candidate" : s.replaceAll("[\\\\/:*?\"<>|]", " ").strip();
	}

	private static String clip(String s) {
		return s == null ? null : s.length() > 300 ? s.substring(0, 300) : s;
	}

}
