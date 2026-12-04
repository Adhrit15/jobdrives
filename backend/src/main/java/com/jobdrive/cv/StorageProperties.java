package com.jobdrive.cv;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** S3-compatible object storage (D-28): SeaweedFS locally, any S3 provider in production. */
@ConfigurationProperties(prefix = "jobdrive.storage")
public record StorageProperties(String endpoint, String region, String bucket, String accessKey, String secretKey,
		boolean pathStyle, Duration signedUrlTtl) {
}
