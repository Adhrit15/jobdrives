package com.jobdrive.user;

import java.util.UUID;

/**
 * The signed-in user as the app sees it. {@code displayName} is the recruiter's name or the
 * seeker's profile name. {@code companyId} and {@code companyName} are set for recruiters.
 * {@code profileComplete} is set for seekers only: false until onboarding is saved.
 * {@code membership} is set for recruiters and admins (D-72): where their company request stands.
 */
public record MeResponse(UUID id, Role role, String phone, String email, boolean mustChangePassword,
		String displayName, UUID companyId, String companyName, Boolean profileComplete, Membership membership,
		boolean hasPassword, boolean googleLinked) {

	/**
	 * {@code status}: NONE (hasn't picked a company), PENDING, ACTIVE, REJECTED or REMOVED.
	 * {@code companyApproval}: PENDING until the platform admin approves a new company.
	 */
	public record Membership(String status, UUID companyId, String companyName, String companyApproval,
			boolean companyActive, boolean companyAdmin, String jobTitle) {

		public static final Membership NONE = new Membership("NONE", null, null, null, false, false, null);

		/** May run drives: an active member of an approved, active company. */
		public boolean canRecruit() {
			return "ACTIVE".equals(status) && "APPROVED".equals(companyApproval) && companyActive;
		}

	}

}
