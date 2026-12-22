package com.jobdrive.gdrive;

/** The few Google OAuth and Drive calls the CV copy needs (D-76). Tests replace this with a fake. */
public interface GoogleDriveClient {

	/** drive.file: the app sees only files it created itself, never the rest of the company's Drive. */
	String SCOPES = "openid email https://www.googleapis.com/auth/drive.file";

	record Tokens(String refreshToken, String accessToken, String email) {
	}

	record Folder(String id, String url) {
	}

	String consentUrl(String state, String redirectUri);

	Tokens exchange(String code, String redirectUri);

	String accessToken(String refreshToken);

	Folder createFolder(String accessToken, String name);

	String upload(String accessToken, String folderId, String name, String mime, byte[] bytes, String description);

	byte[] download(String accessToken, String fileId);

	/** Permanently. A file that is already gone counts as deleted. */
	void delete(String accessToken, String fileId);

	void revoke(String refreshToken);

	/** {@code authFailed}: the company must connect again (access revoked or expired). */
	class DriveException extends RuntimeException {

		private final boolean authFailed;

		public DriveException(String message, boolean authFailed) {
			super(message);
			this.authFailed = authFailed;
		}

		public boolean isAuthFailed() {
			return authFailed;
		}

	}

}
