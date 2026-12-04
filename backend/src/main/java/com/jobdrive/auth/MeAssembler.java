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
		if (u.getRole() == Role.SEEKER) {
			String name = seekers.fullName(u.getId()).orElse(null);
			return new MeResponse(u.getId(), u.getRole(), u.getPhone(), u.getEmail(), false, name, null, null,
					name != null);
		}
		RecruiterView r = u.getRole() == Role.RECRUITER ? staff.recruiterView(u.getId()).orElse(null) : null;
		return new MeResponse(u.getId(), u.getRole(), u.getPhone(), u.getEmail(), u.isMustChangePassword(),
				r == null ? null : r.displayName(), r == null ? null : r.companyId(),
				r == null ? null : r.companyName(), null);
	}

	public SessionResponse session(AuthService.SignedIn s) {
		return new SessionResponse(s.tokens().accessToken(), s.tokens().accessTokenExpiresIn(),
				s.tokens().refreshToken(), of(s.user()));
	}

}
