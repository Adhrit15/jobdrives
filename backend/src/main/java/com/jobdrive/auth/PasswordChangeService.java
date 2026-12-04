package com.jobdrive.auth;

import java.time.Clock;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.auth.token.TokenPair;
import com.jobdrive.auth.token.TokenService;
import com.jobdrive.common.ApiException;
import com.jobdrive.user.PasswordPolicy;
import com.jobdrive.user.User;
import com.jobdrive.user.UserRepository;
import com.jobdrive.user.UserService;

/**
 * Staff change their own password (required after an admin-issued temporary one). All other
 * sessions are signed out; the caller gets a fresh session.
 */
@Service
class PasswordChangeService {

	private final UserRepository users;
	private final PasswordEncoder passwords;
	private final TokenService tokens;
	private final AuditService audit;
	private final Clock clock;

	PasswordChangeService(UserRepository users, PasswordEncoder passwords, TokenService tokens, AuditService audit,
			Clock clock) {
		this.users = users;
		this.passwords = passwords;
		this.tokens = tokens;
		this.audit = audit;
		this.clock = clock;
	}

	record Changed(User user, TokenPair tokens) {
	}

	@Transactional
	Changed change(UUID userId, String currentPassword, String newPassword) {
		User user = users.findById(userId).orElseThrow();
		UserService.ensureActive(user);
		if (!user.getRole().isStaff()) {
			throw new ApiException(HttpStatus.FORBIDDEN, "NO_PASSWORD",
					"Candidate accounts sign in with a one-time code and have no password.");
		}
		if (!passwords.matches(currentPassword == null ? "" : currentPassword, user.getPasswordHash())) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "CURRENT_PASSWORD_WRONG", "Your current password is wrong.");
		}
		PasswordPolicy.check(newPassword, user.getEmail());
		if (newPassword.equals(currentPassword)) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "PASSWORD_TOO_WEAK",
					"Choose a new password, different from the current one.");
		}
		boolean wasTemporary = user.isMustChangePassword();
		user.changePassword(passwords.encode(newPassword), clock.instant());
		tokens.revokeAll(userId);
		users.flush();
		audit.record(new AuditService.Actor(userId, user.getRole().name()), "PASSWORD_CHANGED", "USER", userId,
				null, Map.of("replacedTemporary", wasTemporary));
		return new Changed(user, tokens.issue(user));
	}

}
