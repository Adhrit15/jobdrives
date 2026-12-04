package com.jobdrive.cv;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** A seeker's current CV (D-47). The file itself is in object storage under {@link #storageKey}. */
@Entity
@Table(name = "cv_documents")
public class CvDocument {

	@Id
	private UUID id;

	@Column(name = "seeker_id", nullable = false, unique = true)
	private UUID seekerId;

	@Column(name = "storage_key", nullable = false)
	private String storageKey;

	@Column(name = "file_name", nullable = false)
	private String fileName;

	@Column(nullable = false)
	private String mime;

	@Column(name = "size_bytes", nullable = false)
	private int sizeBytes;

	@Column(nullable = false)
	private String sha256;

	@Column(name = "extracted_text")
	private String extractedText;

	@Column(name = "taxonomy_version", nullable = false)
	private String taxonomyVersion;

	@Column(name = "consent_at", nullable = false)
	private Instant consentAt;

	@Column(name = "consent_version", nullable = false)
	private String consentVersion;

	@Column(name = "uploaded_at", nullable = false)
	private Instant uploadedAt;

	@Column(name = "retention_until", nullable = false)
	private Instant retentionUntil;

	protected CvDocument() {
	}

	CvDocument(UUID seekerId, String storageKey, String fileName, String mime, int sizeBytes, String sha256,
			String extractedText, String taxonomyVersion, String consentVersion, Instant now, Instant retentionUntil) {
		this.id = UUID.randomUUID();
		this.seekerId = seekerId;
		this.storageKey = storageKey;
		this.fileName = fileName;
		this.mime = mime;
		this.sizeBytes = sizeBytes;
		this.sha256 = sha256;
		this.extractedText = extractedText;
		this.taxonomyVersion = taxonomyVersion;
		this.consentAt = now;
		this.consentVersion = consentVersion;
		this.uploadedAt = now;
		this.retentionUntil = retentionUntil;
	}

	/** An enrollment keeps the CV for the retention period from now (D-21). */
	public void extendRetention(Instant until) {
		if (until.isAfter(retentionUntil)) {
			retentionUntil = until;
		}
	}

	public UUID getId() {
		return id;
	}

	public UUID getSeekerId() {
		return seekerId;
	}

	public String getStorageKey() {
		return storageKey;
	}

	public String getFileName() {
		return fileName;
	}

	public String getMime() {
		return mime;
	}

	public int getSizeBytes() {
		return sizeBytes;
	}

	public String getExtractedText() {
		return extractedText;
	}

	public Instant getUploadedAt() {
		return uploadedAt;
	}

	public Instant getRetentionUntil() {
		return retentionUntil;
	}

	public Instant getConsentAt() {
		return consentAt;
	}

}
