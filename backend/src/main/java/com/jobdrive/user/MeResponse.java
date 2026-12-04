package com.jobdrive.user;

import java.util.UUID;

/**
 * The signed-in user as the app sees it. {@code displayName} is the recruiter's name or the
 * seeker's profile name. {@code companyId} and {@code companyName} are set for recruiters.
 * {@code profileComplete} is set for seekers only: false until onboarding is saved.
 */
public record MeResponse(UUID id, Role role, String phone, String email, boolean mustChangePassword,
		String displayName, UUID companyId, String companyName, Boolean profileComplete) {
}
