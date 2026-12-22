package com.jobdrive.gdrive;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.util.StringUtils;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.cv.CvArchive;
import com.jobdrive.cv.StorageProperties;

/**
 * Keeps CV files in one Google Drive owned by the site, so the small free database holds only
 * their text (D-82). Uploads are always saved in the database first; this job copies each file to
 * Drive, reads it back to be sure, and only then clears it from the database. CVs uploaded before
 * the Drive was connected move the same way, and nothing depends on Google at upload time.
 */
@Service
public class CvDriveStorage implements CvArchive {

	static final String STATE_PREFIX = "cv-storage";

	private static final Logger log = LoggerFactory.getLogger(CvDriveStorage.class);
	private static final int BATCH = 20;

	private final JdbcClient jdbc;
	private final GoogleDriveClient google;
	private final DriveSecrets secrets;
	private final StorageProperties storage;
	private final AuditService audit;
	private final TransactionTemplate tx;
	private final Clock clock;
	/** Access tokens last an hour. Keyed by the stored token, so reconnecting never reuses an old one. */
	private volatile Cached cached;

	private record Cached(String tokenEnc, String token, Instant until) {
	}

	private record Connection(String account, String folderId, String folderUrl, String tokenEnc, Timestamp connectedAt,
			String lastError) {
	}

	/** {@code waiting}: files still in the database. {@code databaseBytes}: the whole database's size. */
	public record Status(boolean available, boolean connected, String account, String folderUrl, Instant connectedAt,
			int inDrive, int waiting, String lastError, long databaseBytes) {
	}

	CvDriveStorage(JdbcClient jdbc, GoogleDriveClient google, DriveSecrets secrets, StorageProperties storage,
			AuditService audit, TransactionTemplate tx, Clock clock) {
		this.jdbc = jdbc;
		this.google = google;
		this.secrets = secrets;
		this.storage = storage;
		this.audit = audit;
		this.tx = tx;
		this.clock = clock;
	}

	public Status status() {
		Connection c = connection();
		record Counts(int inDrive, int waiting) {
		}
		Counts n = jdbc.sql("""
				select count(*) filter (where drive_file_id is not null) as in_drive,
				       count(*) filter (where drive_file_id is null) as waiting from cv_blobs
				""").query(Counts.class).single();
		long size = jdbc.sql("select pg_database_size(current_database())").query(Long.class).single();
		return new Status(available(), c != null, c == null ? null : c.account(), c == null ? null : c.folderUrl(),
				c == null ? null : c.connectedAt().toInstant(), n.inDrive(), n.waiting(), c == null ? null : c.lastError(),
				size);
	}

	/** Google's consent page for the platform admin. */
	String connectUrl(UUID adminId, String redirectUri) {
		if (!available()) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "DRIVE_UNAVAILABLE",
					"Google Drive isn't set up on this site yet. Add the Google settings in Render first.");
		}
		long expires = clock.instant().plus(Duration.ofMinutes(15)).getEpochSecond();
		return google.consentUrl(secrets.state(STATE_PREFIX + ":" + adminId + ":" + expires), redirectUri);
	}

	/** Google sent the admin back (the state is already checked). Returns connected, wrong-account, denied or failed. */
	String finishConnect(UUID adminId, String code, String redirectUri) {
		boolean admin = jdbc.sql("select count(*) from users where id = :id and role = 'ADMIN' and status = 'ACTIVE'")
			.param("id", adminId).query(Integer.class).single() > 0;
		if (!admin || !available()) {
			return "denied";
		}
		try {
			GoogleDriveClient.Tokens t = google.exchange(code, redirectUri);
			if (!StringUtils.hasText(t.email())) {
				return "failed";
			}
			Connection before = connection();
			// Files belong to the account that stored them; another account couldn't open them.
			if (before != null && !before.account().equalsIgnoreCase(t.email()) && holdsFiles()) {
				return "wrong-account";
			}
			GoogleDriveClient.Folder folder = google.createFolder(t.accessToken(), "JobDrives CV storage - do not delete");
			Timestamp now = Timestamp.from(clock.instant());
			tx.executeWithoutResult(s -> {
				jdbc.sql("""
						insert into cv_drive_connection (id, account, folder_id, folder_url, token_enc, connected_at)
						values (1, :a, :f, :u, :t, :now)
						on conflict (id) do update set account = :a, folder_id = :f, folder_url = :u, token_enc = :t,
						       connected_at = :now, last_error = null
						""")
					.param("a", t.email()).param("f", folder.id()).param("u", folder.url())
					.param("t", secrets.encrypt(t.refreshToken())).param("now", now).update();
				jdbc.sql("update cv_blobs set move_attempts = 0, next_move_at = :now where drive_file_id is null")
					.param("now", now).update();
				jdbc.sql("update cv_drive_trash set attempts = 0, next_try_at = :now").param("now", now).update();
				audit.record(new Actor(adminId, "ADMIN"), "CV_STORAGE_CONNECTED", "PLATFORM", "cv-storage", null,
						Map.of("account", t.email()));
			});
			return "connected";
		}
		catch (GoogleDriveClient.DriveException e) {
			log.warn("Connecting the CV storage Drive failed: {}", e.getMessage());
			return "failed";
		}
	}

	/** Whether this Google account also stores the site's CVs, so its access must not be revoked. */
	boolean usesAccount(String account) {
		Connection c = connection();
		return c != null && c.account().equalsIgnoreCase(account);
	}

	@Override
	public byte[] fetch(String fileId) {
		Connection c = connection();
		try {
			if (c == null) {
				throw new GoogleDriveClient.DriveException("CV storage isn't connected", true);
			}
			return withToken(c, t -> google.download(t, fileId));
		}
		catch (GoogleDriveClient.DriveException e) {
			log.warn("CV file {} could not be read from Drive: {}", fileId, e.getMessage());
			if (e.isAuthFailed()) {
				recordError(e);
			}
			throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "CV_TEMPORARILY_UNAVAILABLE",
					"This CV can't be opened right now. Try again in a few minutes.");
		}
	}

	/** Moves waiting CVs to Drive and removes deleted ones from it, a few at a time. */
	@Scheduled(fixedDelayString = "${jobdrive.cv-move-delay:60s}", initialDelayString = "45s")
	public void moveDue() {
		if (!available()) {
			return;
		}
		Connection c = connection();
		if (c == null) {
			return;
		}
		if (emptyTrash(c) && moveWaiting(c)) {
			jdbc.sql("update cv_drive_connection set last_error = null where last_error is not null and token_enc = :t")
				.param("t", c.tokenEnc()).update();
		}
	}

	/** False when it stopped on a problem. */
	private boolean moveWaiting(Connection c) {
		record File(String storageKey, String contentType, byte[] bytes, int moveAttempts) {
		}
		for (int i = 0; i < BATCH; i++) {
			// No lock is held during the upload. If two servers overlap in a deploy, the second one's
			// update below matches nothing and its copy is thrown away.
			List<File> next = jdbc.sql("""
					select storage_key, content_type, bytes, move_attempts from cv_blobs
					where drive_file_id is null and next_move_at <= :now order by next_move_at limit 1
					""").param("now", Timestamp.from(clock.instant())).query(File.class).list();
			if (next.isEmpty()) {
				return true;
			}
			File f = next.getFirst();
			String fileId = null;
			try {
				String name = f.storageKey().substring(f.storageKey().lastIndexOf('/') + 1);
				fileId = withToken(c, t -> google.upload(t, c.folderId(), name, f.contentType(), f.bytes(),
						"Stored by JobDrives. Deleting it removes the candidate's CV."));
				String id = fileId;
				if (!Arrays.equals(f.bytes(), withToken(c, t -> google.download(t, id)))) {
					throw new GoogleDriveClient.DriveException("The copy in Drive didn't match the original", false);
				}
				int moved = jdbc.sql("""
						update cv_blobs set drive_file_id = :f, bytes = null
						where storage_key = :k and drive_file_id is null
						""").param("f", fileId).param("k", f.storageKey()).update();
				if (moved == 0) {
					trash(fileId);
				}
			}
			catch (GoogleDriveClient.DriveException e) {
				if (fileId != null) {
					trash(fileId);
				}
				log.warn("Moving CV {} to Drive failed: {}", f.storageKey(), e.getMessage());
				jdbc.sql("update cv_blobs set move_attempts = move_attempts + 1, next_move_at = :next where storage_key = :k")
					.param("next", retryAt(f.moveAttempts())).param("k", f.storageKey()).update();
				recordError(e);
				return false;
			}
		}
		return true;
	}

	private boolean emptyTrash(Connection c) {
		record Item(String fileId, int attempts) {
		}
		List<Item> due = jdbc.sql("""
				select file_id, attempts from cv_drive_trash where next_try_at <= :now order by next_try_at limit :n
				""").param("now", Timestamp.from(clock.instant())).param("n", BATCH).query(Item.class).list();
		for (Item item : due) {
			try {
				withToken(c, t -> {
					google.delete(t, item.fileId());
					return null;
				});
				jdbc.sql("delete from cv_drive_trash where file_id = :f").param("f", item.fileId()).update();
			}
			catch (GoogleDriveClient.DriveException e) {
				log.warn("Deleting {} from Drive failed: {}", item.fileId(), e.getMessage());
				jdbc.sql("update cv_drive_trash set attempts = attempts + 1, next_try_at = :next where file_id = :f")
					.param("next", retryAt(item.attempts())).param("f", item.fileId()).update();
				recordError(e);
				return false;
			}
		}
		return true;
	}

	private void trash(String fileId) {
		jdbc.sql("insert into cv_drive_trash (file_id, next_try_at) values (:f, :now) on conflict do nothing")
			.param("f", fileId).param("now", Timestamp.from(clock.instant())).update();
	}

	/** 1, 2, 4 ... minutes, at most about four hours. It never gives up: the database still has the file. */
	private Timestamp retryAt(int attempts) {
		return Timestamp.from(clock.instant().plus(Duration.ofMinutes(1L << Math.min(attempts, 8))));
	}

	private void recordError(GoogleDriveClient.DriveException e) {
		String m = e.isAuthFailed() ? "Google Drive access was removed. Connect the same account again." : e.getMessage();
		jdbc.sql("update cv_drive_connection set last_error = :e")
			.param("e", m.length() > 300 ? m.substring(0, 300) : m).update();
	}

	private <T> T withToken(Connection c, Function<String, T> call) {
		Cached hit = cached;
		if (hit != null && hit.tokenEnc().equals(c.tokenEnc()) && hit.until().isAfter(clock.instant())) {
			try {
				return call.apply(hit.token());
			}
			catch (GoogleDriveClient.DriveException e) {
				if (!e.isAuthFailed()) {
					throw e;
				}
				cached = null;
			}
		}
		String token = google.accessToken(secrets.decrypt(c.tokenEnc()));
		cached = new Cached(c.tokenEnc(), token, clock.instant().plus(Duration.ofMinutes(50)));
		return call.apply(token);
	}

	private boolean holdsFiles() {
		return jdbc.sql("""
				select exists (select 1 from cv_blobs where drive_file_id is not null)
				    or exists (select 1 from cv_drive_trash)
				""").query(Boolean.class).single();
	}

	private Connection connection() {
		return jdbc.sql("""
				select account, folder_id, folder_url, token_enc, connected_at, last_error from cv_drive_connection
				""").query(Connection.class).optional().orElse(null);
	}

	private boolean available() {
		return storage.type() == StorageProperties.Type.DATABASE && secrets.available();
	}

}
