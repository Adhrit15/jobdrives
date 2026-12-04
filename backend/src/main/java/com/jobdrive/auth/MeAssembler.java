package com.jobdrive.auth;

import org.springframework.stereotype.Component;

import com.jobdrive.company.RecruiterView;
import com.jobdrive.company.StaffAccess;
import com.jobdrive.user.MeResponse;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;

@Component
public class MeAssembler {

	private final StaffAccess staff;

	MeAssembler(StaffAccess staff) {
		this.staff = staff;
	}

	public MeResponse of(User u) {
		RecruiterView r = u.getRole() == Role.RECRUITER ? staff.recruiterView(u.getId()).orElse(null) : null;
		return new MeResponse(u.getId(), u.getRole(), u.getPhone(), u.getEmail(), u.isMustChangePassword(),
				r == null ? null : r.displayName(), r == null ? null : r.companyId(),
				r == null ? null : r.companyName());
	}

	public SessionResponse session(AuthService.SignedIn s) {
		return new SessionResponse(s.tokens().accessToken(), s.tokens().accessTokenExpiresIn(),
				s.tokens().refreshToken(), of(s.user()));
	}

}
