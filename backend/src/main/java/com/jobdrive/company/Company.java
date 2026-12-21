package com.jobdrive.company;

import java.text.Normalizer;
import java.time.Instant;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "companies")
public class Company {

	@Id
	private UUID id;

	@Column(nullable = false)
	private String name;

	@Column(nullable = false)
	private String slug;

	@Column(nullable = false)
	private boolean active;

	/** PENDING until the platform admin approves a self-registered company (D-72). */
	@Column(nullable = false)
	private String approval;

	private String website;

	@Column(name = "created_by")
	private UUID createdBy;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected Company() {
	}

	Company(String name, Instant now) {
		this.id = UUID.randomUUID();
		this.name = name;
		this.slug = slugify(name);
		this.active = true;
		this.approval = "APPROVED";
		this.createdAt = now;
		this.updatedAt = now;
	}

	/** Registered by a recruiter: waits for the platform admin. */
	static Company registered(String name, String website, UUID by, boolean approved, Instant now) {
		Company c = new Company(name, now);
		c.website = website;
		c.createdBy = by;
		c.approval = approved ? "APPROVED" : "PENDING";
		return c;
	}

	void decide(boolean approve, Instant now) {
		this.approval = approve ? "APPROVED" : "REJECTED";
		this.updatedAt = now;
	}

	void setWebsite(String website, Instant now) {
		this.website = website;
		this.updatedAt = now;
	}

	public boolean isApproved() {
		return "APPROVED".equals(approval);
	}

	public String getApproval() {
		return approval;
	}

	public String getWebsite() {
		return website;
	}

	public UUID getCreatedBy() {
		return createdBy;
	}

	void rename(String newName, Instant now) {
		this.name = newName;
		this.slug = slugify(newName);
		this.updatedAt = now;
	}

	void setActive(boolean active, Instant now) {
		this.active = active;
		this.updatedAt = now;
	}

	/** "Wipro Ltd." becomes "wipro-ltd". Accents are stripped. */
	static String slugify(String name) {
		String ascii = Normalizer.normalize(name, Normalizer.Form.NFKD).replaceAll("\\p{M}", "");
		String slug = ascii.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "-").replaceAll("(^-+|-+$)", "");
		return slug.length() > 80 ? slug.substring(0, 80).replaceAll("-+$", "") : slug;
	}

	Map<String, Object> auditView() {
		return Map.of("name", name, "slug", slug, "active", active, "approval", approval,
				"website", website == null ? "" : website);
	}

	public UUID getId() {
		return id;
	}

	public String getName() {
		return name;
	}

	public String getSlug() {
		return slug;
	}

	public boolean isActive() {
		return active;
	}

	public Instant getCreatedAt() {
		return createdAt;
	}

}
