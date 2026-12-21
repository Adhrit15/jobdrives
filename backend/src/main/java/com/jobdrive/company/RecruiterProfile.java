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

	/** Company admins approve recruiters who ask to join (D-72). */
	@Column(name = "company_admin", nullable = false)
	private boolean companyAdmin;

	/** PENDING (asked to join), ACTIVE, REJECTED or REMOVED. */
	@Column(nullable = false)
	private String status;

	@Column(name = "job_title")
	private String jobTitle;

	@Column(name = "decided_by")
	private UUID decidedBy;

	@Column(name = "decided_at")
	private Instant decidedAt;

	protected RecruiterProfile() {
	}

	RecruiterProfile(UUID userId, UUID companyId, String displayName, UUID createdBy, Instant now) {
		this.userId = userId;
		this.companyId = companyId;
		this.displayName = displayName;
		this.createdBy = createdBy;
		this.createdAt = now;
		this.status = "ACTIVE";
	}

	/** A recruiter's own request to join, or the founder of a company they registered. */
	static RecruiterProfile requested(UUID userId, UUID companyId, String displayName, String jobTitle,
			boolean founder, Instant now) {
		RecruiterProfile p = new RecruiterProfile(userId, companyId, displayName, userId, now);
		p.jobTitle = jobTitle;
		p.status = founder ? "ACTIVE" : "PENDING";
		p.companyAdmin = founder;
		return p;
	}

	/** Asking again (another company, or after a rejection) replaces the old request. */
	void reapply(UUID companyId, String displayName, String jobTitle, boolean founder, Instant now) {
		this.companyId = companyId;
		this.displayName = displayName;
		this.jobTitle = jobTitle;
		this.status = founder ? "ACTIVE" : "PENDING";
		this.companyAdmin = founder;
		this.decidedBy = null;
		this.decidedAt = null;
		this.createdAt = now;
	}

	void decide(String status, UUID by, Instant now) {
		this.status = status;
		this.decidedBy = by;
		this.decidedAt = now;
		if (!"ACTIVE".equals(status)) {
			this.companyAdmin = false;
		}
	}

	void setCompanyAdmin(boolean admin) {
		this.companyAdmin = admin;
	}

	public boolean isCompanyAdmin() {
		return companyAdmin;
	}

	public String getStatus() {
		return status;
	}

	public boolean isActive() {
		return "ACTIVE".equals(status);
	}

	public String getJobTitle() {
		return jobTitle;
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
