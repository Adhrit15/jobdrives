package com.jobdrive.cv;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * @param maxBytes largest accepted CV (brief: under 5 MB)
 * @param maxTextChars extracted text kept for matching; the rest is ignored
 * @param retention how long a CV is kept after the later of upload and last enrollment (D-21)
 * @param consentVersion the consent wording the seeker agreed to, stored with each CV
 * @param retentionCron when the nightly clean-up runs (server time)
 */
@ConfigurationProperties(prefix = "jobdrive.cv")
public record CvProperties(long maxBytes, int maxTextChars, Duration retention, String consentVersion,
		String retentionCron) {
}
