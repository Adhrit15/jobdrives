package com.jobdrive.user;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "users")
public class User {

	@Id
	private UUID id;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false)
	private Role role;

	private String phone;

	/** Always stored lower-cased (see Destination); the column is citext as a second guard. */
	@Column(columnDefinition = "citext")
	private String email;

	@Column(name = "password_hash")
	private String passwordHash;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false)
	private UserStatus status;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	@Column(name = "last_login_at")
	private Instant lastLoginAt;

	@Column(name = "must_change_password", nullable = false)
	private boolean mustChangePassword;

	@Column(name = "deleted_at")
	private Instant deletedAt;

	protected User() {
	}

	private User(Role role, String phone, String email, String passwordHash, Instant now) {
		this.id = UUID.randomUUID();
		this.role = role;
		this.phone = phone;
		this.email = email;
		this.passwordHash = passwordHash;
		this.status = UserStatus.ACTIVE;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public static User seeker(String phone, String email, Instant now) {
		return new User(Role.SEEKER, phone, email, null, now);
	}

	public static User staff(Role role, String email, String passwordHash, Instant now) {
		if (!role.isStaff()) {
			throw new IllegalArgumentException("staff role required");
		}
		return new User(role, null, email, passwordHash, now);
	}

	public boolean isActive() {
		return status == UserStatus.ACTIVE;
	}

	public void recordLogin(Instant now) {
		this.lastLoginAt = now;
		this.updatedAt = now;
	}

	/** Admin-issued password: the owner must replace it at next sign-in. */
	public void setTemporaryPassword(String hash, Instant now) {
		requireStaff();
		this.passwordHash = hash;
		this.mustChangePassword = true;
		this.updatedAt = now;
	}

	/** Password chosen by the owner. */
	public void changePassword(String hash, Instant now) {
		requireStaff();
		this.passwordHash = hash;
		this.mustChangePassword = false;
		this.updatedAt = now;
	}

	public void setStatus(UserStatus status, Instant now) {
		this.status = status;
		this.updatedAt = now;
	}

	/**
	 * "Delete my account" (D-22, D-45): the row stays so references keep working, but it no
	 * longer identifies anyone. Signing in again with the same number starts a new account.
	 */
	public void markDeleted(Instant now) {
		if (role.isStaff()) {
			throw new IllegalStateException("staff accounts are disabled, not deleted");
		}
		this.status = UserStatus.DELETED;
		this.phone = null;
		this.email = null;
		this.deletedAt = now;
		this.updatedAt = now;
	}

	private void requireStaff() {
		if (!role.isStaff()) {
			throw new IllegalStateException("only staff accounts have passwords");
		}
	}

	public boolean isMustChangePassword() {
		return mustChangePassword;
	}

	public UUID getId() {
		return id;
	}

	public Role getRole() {
		return role;
	}

	public String getPhone() {
		return phone;
	}

	public String getEmail() {
		return email;
	}

	public String getPasswordHash() {
		return passwordHash;
	}

	public UserStatus getStatus() {
		return status;
	}

	public Instant getCreatedAt() {
		return createdAt;
	}

	public Instant getLastLoginAt() {
		return lastLoginAt;
	}

}
