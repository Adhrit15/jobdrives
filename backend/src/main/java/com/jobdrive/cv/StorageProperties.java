package com.jobdrive.cv;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** S3-compatible object storage (D-28): SeaweedFS locally, any S3 provider in production. */
@ConfigurationProperties(prefix = "jobdrive.storage")
public record StorageProperties(Type type, String endpoint, String region, String bucket, String accessKey, String secretKey,
		boolean pathStyle, Duration signedUrlTtl) {

	/** S3: any S3-compatible service. DATABASE: CV bytes in PostgreSQL, for the free demo deployment (D-68). */
	public enum Type {
		S3, DATABASE
	}

	public StorageProperties {
		type = type == null ? Type.S3 : type;
	}
}
