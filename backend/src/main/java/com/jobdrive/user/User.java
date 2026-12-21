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

	/** The name given at sign-up; seekers' profile name and recruiters' profile name take over later. */
	@Column(name = "display_name")
	private String displayName;

	/** Set when the owner proved the address: an emailed code, or a Google sign-in (D-71). */
	@Column(name = "email_verified_at")
	private Instant emailVerifiedAt;

	/** Google's stable account id, once the owner has signed in with Google. */
	@Column(name = "google_sub")
	private String googleSub;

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

	/** Self-service sign-up with email and password (D-71). Any role but ADMIN. */
	public static User withPassword(Role role, String email, String passwordHash, String name, Instant now) {
		if (role == Role.ADMIN) {
			throw new IllegalArgumentException("admins are never self-registered");
		}
		User u = new User(role, null, email, passwordHash, now);
		u.displayName = name;
		return u;
	}

	/** Self-service sign-up with Google: the address is already verified. */
	public static User withGoogle(Role role, String email, String googleSub, String name, Instant now) {
		if (role == Role.ADMIN) {
			throw new IllegalArgumentException("admins are never self-registered");
		}
		User u = new User(role, null, email, null, now);
		u.displayName = name;
		u.googleSub = googleSub;
		u.emailVerifiedAt = now;
		return u;
	}

	public static User staff(Role role, String email, String passwordHash, Instant now) {
		if (!role.isStaff()) {
			throw new IllegalArgumentException("staff role required");
		}
		// An admin typed the address and sends the temporary password there (D-71).
		User u = new User(role, null, email, passwordHash, now);
		u.emailVerifiedAt = now;
		return u;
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

	/** Password chosen by the owner (any role, D-71). */
	public void changePassword(String hash, Instant now) {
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
		this.passwordHash = null;
		this.googleSub = null;
		this.displayName = null;
		this.deletedAt = now;
		this.updatedAt = now;
	}

	private void requireStaff() {
		if (!role.isStaff()) {
			throw new IllegalStateException("only staff accounts have passwords");
		}
	}

	public void markEmailVerified(Instant now) {
		if (emailVerifiedAt == null) {
			emailVerifiedAt = now;
			updatedAt = now;
		}
	}

	/**
	 * Links a Google account to this one. If the address was never verified, a password set by
	 * whoever registered it first is dropped: Google has just proved who owns the address.
	 */
	public void linkGoogle(String sub, Instant now) {
		if (emailVerifiedAt == null) {
			passwordHash = null;
			emailVerifiedAt = now;
		}
		googleSub = sub;
		updatedAt = now;
	}

	public String getDisplayName() {
		return displayName;
	}

	public void setDisplayName(String name, Instant now) {
		this.displayName = name;
		this.updatedAt = now;
	}

	public boolean isEmailVerified() {
		return emailVerifiedAt != null;
	}

	public String getGoogleSub() {
		return googleSub;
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
