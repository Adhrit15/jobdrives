package com.jobdrive.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.util.StringUtils;

/**
 * Site-wide settings (D-71, D-76, D-78): the Google OAuth client, the public address and the key
 * that encrypts stored connector tokens. All optional; features that need one say so when it is blank.
 */
@ConfigurationProperties(prefix = "jobdrive")
public record PlatformProperties(Google google, String publicUrl, String connectorKey) {

	public record Google(String clientId, String clientSecret) {

		public boolean signInEnabled() {
			return StringUtils.hasText(clientId);
		}

		/** Drive needs the secret too: the server exchanges the consent code itself. */
		public boolean driveEnabled() {
			return signInEnabled() && StringUtils.hasText(clientSecret);
		}

	}

	public PlatformProperties {
		if (google == null) {
			google = new Google(null, null);
		}
	}

}
