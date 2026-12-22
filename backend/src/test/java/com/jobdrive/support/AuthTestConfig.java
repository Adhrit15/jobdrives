package com.jobdrive.support;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;

import com.jobdrive.auth.otp.Destination;
import com.jobdrive.auth.otp.OtpDelivery;

/** Test doubles: capture sent OTPs instead of logging them, and a clock tests can move. */
@TestConfiguration(proxyBeanMethods = false)
public class AuthTestConfig {

	@Bean
	@Primary
	RecordingOtpDelivery recordingOtpDelivery() {
		return new RecordingOtpDelivery();
	}

	@Bean
	@Primary
	MutableClock mutableClock() {
		return new MutableClock();
	}

	@Bean
	@Primary
	MemoryCvStorage memoryCvStorage() {
		return new MemoryCvStorage();
	}

	@Bean
	@Primary
	FakeGoogleIdTokens fakeGoogleIdTokens() {
		return new FakeGoogleIdTokens();
	}

	@Bean
	@Primary
	FakeGoogleDrive fakeGoogleDrive() {
		return new FakeGoogleDrive();
	}

	/** ID tokens are "google:sub:email:name" (or "google-unverified:..."); anything else is refused. */
	public static class FakeGoogleIdTokens implements com.jobdrive.auth.google.GoogleIdTokens {

		public static String token(String sub, String email, String name) {
			return "google:" + sub + ":" + email + ":" + name;
		}

		@Override
		public GoogleIdentity verify(String idToken) {
			String[] p = idToken.split(":", 4);
			if (p.length != 4 || !p[0].startsWith("google")) {
				throw new com.jobdrive.common.ApiException(org.springframework.http.HttpStatus.UNAUTHORIZED,
						"GOOGLE_TOKEN_INVALID", "Google sign-in didn't work.");
			}
			return new GoogleIdentity(p[1], p[2], p[0].equals("google"), p[3]);
		}

	}

	/** Records uploads instead of calling Google. */
	public static class FakeGoogleDrive implements com.jobdrive.gdrive.GoogleDriveClient {

		public final java.util.List<String> uploads = new java.util.concurrent.CopyOnWriteArrayList<>();
		public volatile boolean failAuth;
		public volatile boolean corruptDownloads;
		public volatile String email = "hr@company.test";
		public final Map<String, byte[]> stored = new ConcurrentHashMap<>();
		public final java.util.List<String> revoked = new java.util.concurrent.CopyOnWriteArrayList<>();

		@Override
		public String consentUrl(String state, String redirectUri) {
			return "https://accounts.test/consent?state=" + state + "&redirect_uri=" + redirectUri;
		}

		@Override
		public Tokens exchange(String code, String redirectUri) {
			return new Tokens("refresh-" + code, "access-" + code, email);
		}

		@Override
		public String accessToken(String refreshToken) {
			if (failAuth) {
				throw new DriveException("invalid_grant", true);
			}
			return "access-" + refreshToken;
		}

		@Override
		public Folder createFolder(String accessToken, String name) {
			return new Folder("folder-1", "https://drive.test/folder-1");
		}

		@Override
		public String upload(String accessToken, String folderId, String name, String mime, byte[] bytes,
				String description) {
			uploads.add(folderId + "/" + name);
			String id = "file-" + java.util.UUID.randomUUID();
			stored.put(id, bytes);
			return id;
		}

		@Override
		public byte[] download(String accessToken, String fileId) {
			byte[] b = stored.get(fileId);
			if (b == null) {
				throw new DriveException("Google answered 404", false);
			}
			return corruptDownloads ? new byte[] { 0 } : b;
		}

		@Override
		public void delete(String accessToken, String fileId) {
			stored.remove(fileId);
		}

		@Override
		public void revoke(String refreshToken) {
			revoked.add(refreshToken);
		}

	}

	/** Keeps CV files in memory; signed URLs point at a fake host. */
	public static class MemoryCvStorage implements com.jobdrive.cv.CvStorage {

		public final Map<String, byte[]> files = new ConcurrentHashMap<>();

		@Override
		public void put(String key, byte[] bytes, String contentType) {
			files.put(key, bytes);
		}

		@Override
		public void delete(String key) {
			files.remove(key);
		}

		@Override
		public byte[] get(String key) {
			return files.get(key);
		}

		@Override
		public java.net.URI signedUrl(String key, String downloadName, Duration ttl) {
			return java.net.URI.create("https://storage.test/" + key + "?expires=" + ttl.toSeconds());
		}

	}

	public static class RecordingOtpDelivery implements OtpDelivery {

		private final Map<String, String> lastCodeByDestination = new ConcurrentHashMap<>();

		@Override
		public void deliver(Destination destination, String code) {
			lastCodeByDestination.put(destination.value(), code);
		}

		public String lastCode(String normalisedDestination) {
			return lastCodeByDestination.get(normalisedDestination);
		}

	}

	public static class MutableClock extends Clock {

		private volatile Duration offset = Duration.ZERO;

		public void advance(Duration d) {
			offset = offset.plus(d);
		}

		public void reset() {
			offset = Duration.ZERO;
		}

		/** Moves the clock so that now is (about) {@code at}. */
		public void set(Instant at) {
			offset = Duration.between(Instant.now(), at);
		}

		@Override
		public Instant instant() {
			return Instant.now().plus(offset);
		}

		@Override
		public ZoneId getZone() {
			return ZoneOffset.UTC;
		}

		@Override
		public Clock withZone(ZoneId zone) {
			throw new UnsupportedOperationException();
		}

	}

}
