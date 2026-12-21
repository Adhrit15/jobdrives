package com.jobdrive.company;

import java.time.Instant;
import java.util.UUID;

import com.jobdrive.user.UserStatus;

/** A recruiter as the admin screens show it. */
public record RecruiterView(UUID id, String email, String displayName, UUID companyId, String companyName,
		boolean companyActive, UserStatus status, boolean mustChangePassword, Instant lastLoginAt,
		Instant createdAt, String membership, boolean companyAdmin) {
}
