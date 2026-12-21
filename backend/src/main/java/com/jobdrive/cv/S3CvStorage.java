package com.jobdrive.cv;

import java.net.URI;
import java.time.Duration;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.checksums.RequestChecksumCalculation;
import software.amazon.awssdk.core.checksums.ResponseChecksumValidation;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;

/**
 * CV storage on any S3-compatible service through the standard S3 API only, so moving from
 * SeaweedFS to AWS S3, Cloudflare R2 or MinIO is a change of {@code S3_ENDPOINT} (D-28).
 */
@Component
@ConditionalOnProperty(name = "jobdrive.storage.type", havingValue = "S3", matchIfMissing = true)
class S3CvStorage implements CvStorage, AutoCloseable {

	private final S3Client s3;
	private final S3Presigner presigner;
	private final String bucket;

	S3CvStorage(StorageProperties p) {
		var credentials = StaticCredentialsProvider.create(AwsBasicCredentials.create(p.accessKey(), p.secretKey()));
		var config = S3Configuration.builder().pathStyleAccessEnabled(p.pathStyle()).build();
		this.s3 = S3Client.builder()
			.endpointOverride(URI.create(p.endpoint()))
			.region(Region.of(p.region()))
			.credentialsProvider(credentials)
			.serviceConfiguration(config)
			// Only send checksums the S3 API requires: not every S3-compatible server supports the newer ones.
			.requestChecksumCalculation(RequestChecksumCalculation.WHEN_REQUIRED)
			.responseChecksumValidation(ResponseChecksumValidation.WHEN_REQUIRED)
			.build();
		this.presigner = S3Presigner.builder()
			.endpointOverride(URI.create(p.endpoint()))
			.region(Region.of(p.region()))
			.credentialsProvider(credentials)
			.serviceConfiguration(config)
			.build();
		this.bucket = p.bucket();
	}

	@Override
	public void put(String key, byte[] bytes, String contentType) {
		s3.putObject(b -> b.bucket(bucket).key(key).contentType(contentType), RequestBody.fromBytes(bytes));
	}

	@Override
	public byte[] get(String key) {
		return s3.getObjectAsBytes(b -> b.bucket(bucket).key(key)).asByteArray();
	}

	@Override
	public void delete(String key) {
		s3.deleteObject(b -> b.bucket(bucket).key(key));
	}

	@Override
	public URI signedUrl(String key, String downloadName, Duration ttl) {
		String safeName = downloadName.replaceAll("[^A-Za-z0-9._ -]", "_");
		return URI.create(presigner.presignGetObject(r -> r.signatureDuration(ttl)
			.getObjectRequest(g -> g.bucket(bucket).key(key)
				.responseContentDisposition("inline; filename=\"" + safeName + "\"")))
			.url()
			.toString());
	}

	@Override
	public void close() {
		presigner.close();
		s3.close();
	}

}
