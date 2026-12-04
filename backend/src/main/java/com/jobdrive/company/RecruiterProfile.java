package com.jobdrive.company;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "recruiter_profiles")
public class RecruiterProfile {

	@Id
	@Column(name = "user_id")
	private UUID userId;

	@Column(name = "company_id", nullable = false)
	private UUID companyId;

	@Column(name = "display_name", nullable = false)
	private String displayName;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "created_by", nullable = false)
	private UUID createdBy;

	protected RecruiterProfile() {
	}

	RecruiterProfile(UUID userId, UUID companyId, String displayName, UUID createdBy, Instant now) {
		this.userId = userId;
		this.companyId = companyId;
		this.displayName = displayName;
		this.createdBy = createdBy;
		this.createdAt = now;
	}

	public UUID getUserId() {
		return userId;
	}

	public UUID getCompanyId() {
		return companyId;
	}

	public String getDisplayName() {
		return displayName;
	}

}
