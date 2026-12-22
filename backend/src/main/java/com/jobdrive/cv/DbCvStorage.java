package com.jobdrive.cv;

import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.util.Optional;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

import com.jobdrive.config.SecurityProperties;

/**
 * CV storage for free hosting (D-68): files are saved in PostgreSQL and, once the site's Google
 * Drive is connected, moved there in the background (D-82). Files are still private: they
 * are only served through {@link CvFileController} with a URL signed by HMAC-SHA256 that
 * expires after {@code signed-url-ttl}, the same rule as S3 presigned URLs.
 */
@Component
@ConditionalOnProperty(name = "jobdrive.storage.type", havingValue = "DATABASE")
class DbCvStorage implements CvStorage {

	record Blob(String contentType, byte[] bytes) {
	}

	private final JdbcClient jdbc;
	private final CvArchive archive;
	private final TransactionTemplate ownTx;
	private final SecretKeySpec key;
	private final Clock clock;

	DbCvStorage(JdbcClient jdbc, CvArchive archive, PlatformTransactionManager txm, SecurityProperties security, Clock clock) {
		this.jdbc = jdbc;
		this.archive = archive;
		this.ownTx = new TransactionTemplate(txm);
		this.ownTx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
		// A key of its own, derived from the JWT secret, so a file link can't be turned into a token.
		this.key = new SecretKeySpec(("cv-file-link:" + security.jwtSecret()).getBytes(StandardCharsets.UTF_8),
				"HmacSHA256");
		this.clock = clock;
	}

	@Override
	public void put(String storageKey, byte[] bytes, String contentType) {
		jdbc.sql("""
				INSERT INTO cv_blobs (storage_key, content_type, bytes, next_move_at) VALUES (:k, :t, :b, :now)
				ON CONFLICT (storage_key) DO UPDATE SET content_type = :t, bytes = :b""")
			.param("now", Timestamp.from(clock.instant()))
			.param("k", storageKey)
			.param("t", contentType)
			.param("b", bytes)
			.update();
	}

	@Override
	public byte[] get(String storageKey) {
		return find(storageKey).orElseThrow(CvService::notFound).bytes();
	}

	@Override
	public void delete(String storageKey) {
		// Its own transaction: this runs after the caller's has committed, when joining it would save nothing.
		ownTx.executeWithoutResult(s -> jdbc.sql("""
				WITH gone AS (DELETE FROM cv_blobs WHERE storage_key = :k RETURNING drive_file_id)
				INSERT INTO cv_drive_trash (file_id, next_try_at)
				SELECT drive_file_id, :now FROM gone WHERE drive_file_id IS NOT NULL
				ON CONFLICT DO NOTHING""")
			.param("k", storageKey)
			.param("now", Timestamp.from(clock.instant()))
			.update());
	}

	@Override
	public URI signedUrl(String storageKey, String downloadName, Duration ttl) {
		String safeName = downloadName.replaceAll("[^A-Za-z0-9._ -]", "_");
		long expires = clock.instant().plus(ttl).getEpochSecond();
		return ServletUriComponentsBuilder.fromCurrentContextPath()
			.path(CvFileController.PATH)
			.queryParam("k", storageKey)
			.queryParam("n", safeName)
			.queryParam("e", expires)
			.queryParam("s", sign(storageKey, safeName, expires))
			.encode()
			.build()
			.toUri();
	}

	/** The file, if the link is genuine and not expired. */
	Optional<Blob> open(String storageKey, String name, long expires, String signature) {
		if (expires < clock.instant().getEpochSecond()) {
			return Optional.empty();
		}
		byte[] expected = sign(storageKey, name, expires).getBytes(StandardCharsets.US_ASCII);
		byte[] actual = (signature == null ? "" : signature).getBytes(StandardCharsets.US_ASCII);
		if (!MessageDigest.isEqual(expected, actual)) {
			return Optional.empty();
		}
		return find(storageKey);
	}

	private Optional<Blob> find(String storageKey) {
		record Row(String contentType, byte[] bytes, String driveFileId) {
		}
		return jdbc.sql("SELECT content_type, bytes, drive_file_id FROM cv_blobs WHERE storage_key = :k")
			.param("k", storageKey)
			.query((rs, i) -> new Row(rs.getString(1), rs.getBytes(2), rs.getString(3)))
			.optional()
			.map(r -> new Blob(r.contentType(), r.bytes() != null ? r.bytes() : archive.fetch(r.driveFileId())));
	}

	private String sign(String storageKey, String name, long expires) {
		try {
			Mac mac = Mac.getInstance("HmacSHA256");
			mac.init(key);
			byte[] out = mac.doFinal((storageKey + "\n" + name + "\n" + expires).getBytes(StandardCharsets.UTF_8));
			return java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(out);
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

}
