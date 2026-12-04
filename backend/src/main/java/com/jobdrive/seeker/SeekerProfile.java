package com.jobdrive.seeker;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** A seeker's onboarding profile (D-09 to D-12). Values arrive already validated and tidied. */
@Entity
@Table(name = "seeker_profiles")
public class SeekerProfile {

	@Id
	@Column(name = "user_id")
	private UUID userId;

	@Column(name = "full_name", nullable = false)
	private String fullName;

	@Column(name = "degree_code", nullable = false)
	private String degreeCode;

	@Column(name = "degree_other")
	private String degreeOther;

	@Column(name = "branch_code", nullable = false)
	private String branchCode;

	@Column(name = "branch_other")
	private String branchOther;

	@Column(name = "batch_year", nullable = false)
	private short batchYear;

	@Column(name = "aggregate_pct", nullable = false, precision = 5, scale = 2)
	private BigDecimal aggregatePct;

	@Column(name = "city_code", nullable = false)
	private String cityCode;

	@Column(name = "city_other")
	private String cityOther;

	@Column(name = "experience_months", nullable = false)
	private int experienceMonths;

	@Column(name = "experience_summary")
	private String experienceSummary;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected SeekerProfile() {
	}

	SeekerProfile(UUID userId, Instant now) {
		this.userId = userId;
		this.createdAt = now;
	}

	void update(ProfileValues v, Instant now) {
		this.fullName = v.fullName();
		this.degreeCode = v.degreeCode();
		this.degreeOther = v.degreeOther();
		this.branchCode = v.branchCode();
		this.branchOther = v.branchOther();
		this.batchYear = (short) v.batchYear();
		this.aggregatePct = v.aggregatePct();
		this.cityCode = v.cityCode();
		this.cityOther = v.cityOther();
		this.experienceMonths = v.experienceMonths();
		this.experienceSummary = v.experienceSummary();
		this.updatedAt = now;
	}

	/** The cleaned-up form of a {@link ProfileRequest}. */
	record ProfileValues(String fullName, String degreeCode, String degreeOther, String branchCode, String branchOther,
			int batchYear, BigDecimal aggregatePct, String cityCode, String cityOther, int experienceMonths,
			String experienceSummary) {
	}

	public UUID getUserId() {
		return userId;
	}

	public String getFullName() {
		return fullName;
	}

	public String getDegreeCode() {
		return degreeCode;
	}

	public String getDegreeOther() {
		return degreeOther;
	}

	public String getBranchCode() {
		return branchCode;
	}

	public String getBranchOther() {
		return branchOther;
	}

	public int getBatchYear() {
		return batchYear;
	}

	public BigDecimal getAggregatePct() {
		return aggregatePct;
	}

	public String getCityCode() {
		return cityCode;
	}

	public String getCityOther() {
		return cityOther;
	}

	public int getExperienceMonths() {
		return experienceMonths;
	}

	public String getExperienceSummary() {
		return experienceSummary;
	}

	public Instant getUpdatedAt() {
		return updatedAt;
	}

}
