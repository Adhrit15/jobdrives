package com.jobdrive.auth;

import org.springframework.stereotype.Component;

import com.jobdrive.company.RecruiterView;
import com.jobdrive.company.StaffAccess;
import com.jobdrive.seeker.SeekerProfileService;
import com.jobdrive.user.MeResponse;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;

@Component
public class MeAssembler {

	private final StaffAccess staff;
	private final SeekerProfileService seekers;

	MeAssembler(StaffAccess staff, SeekerProfileService seekers) {
		this.staff = staff;
		this.seekers = seekers;
	}

	public MeResponse of(User u) {
		boolean hasPassword = u.getPasswordHash() != null;
		boolean google = u.getGoogleSub() != null;
		if (u.getRole() == Role.SEEKER) {
			String name = seekers.fullName(u.getId()).orElse(null);
			return new MeResponse(u.getId(), u.getRole(), u.getPhone(), u.getEmail(), false,
					name != null ? name : u.getDisplayName(), null, null, name != null, null, hasPassword, google);
		}
		MeResponse.Membership m = staff.membership(u.getId());
		RecruiterView r = staff.recruiterView(u.getId()).orElse(null);
		String name = r != null ? r.displayName() : u.getDisplayName();
		return new MeResponse(u.getId(), u.getRole(), u.getPhone(), u.getEmail(), u.isMustChangePassword(), name,
				m.companyId(), m.companyName(), null, m, hasPassword, google);
	}

	public SessionResponse session(AuthService.SignedIn s) {
		return new SessionResponse(s.tokens().accessToken(), s.tokens().accessTokenExpiresIn(),
				s.tokens().refreshToken(), of(s.user()));
	}

}
