package com.jobdrive.user;

import java.util.UUID;

/**
 * The signed-in user as the app sees it. {@code displayName}, {@code companyId} and
 * {@code companyName} are set for recruiters; seeker profile fields join in step 1.3.
 */
public record MeResponse(UUID id, Role role, String phone, String email, boolean mustChangePassword,
		String displayName, UUID companyId, String companyName) {
}
