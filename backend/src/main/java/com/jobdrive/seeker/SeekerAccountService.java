package com.jobdrive.seeker;

import java.time.Clock;
import java.util.Map;
import java.util.UUID;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.auth.token.TokenService;
import com.jobdrive.cv.CvService;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;
import com.jobdrive.user.UserService;

/**
 * "Delete my account" (D-22, D-45). Everything happens in one transaction. Later steps add
 * their own clean-up here: CV files and text (1.4); cancelling active enrollments and
 * anonymising past ones (1.7).
 */
@Service
public class SeekerAccountService {

	private final UserService users;
	private final SeekerProfileService profiles;
	private final TokenService tokens;
	private final AuditService audit;
	private final CvService cvs;
	private final com.jobdrive.enrollment.EnrollmentService enrollments;
	private final Clock clock;

	SeekerAccountService(UserService users, SeekerProfileService profiles, TokenService tokens, AuditService audit,
			CvService cvs, com.jobdrive.enrollment.EnrollmentService enrollments, Clock clock) {
		this.enrollments = enrollments;
		this.users = users;
		this.profiles = profiles;
		this.cvs = cvs;
		this.tokens = tokens;
		this.audit = audit;
		this.clock = clock;
	}

	@Transactional
	public void delete(UUID userId) {
		User user = users.getActive(userId);
		if (user.getRole() != Role.SEEKER) {
			throw new IllegalStateException("only seekers delete their own account");
		}
		// Enrollments first, so their slots are freed and offered to the waitlist (D-22).
		enrollments.eraseFor(userId);
		profiles.delete(userId);
		cvs.eraseFor(userId);
		user.markDeleted(clock.instant());
		tokens.revokeAll(userId);
		// Only the id and the status change: nothing that identifies the person (D-40, D-44).
		audit.record(new AuditService.Actor(userId, Role.SEEKER.name()), "SEEKER_ACCOUNT_DELETED", "USER", userId,
				Map.of("status", "ACTIVE"), Map.of("status", "DELETED"));
	}

}
