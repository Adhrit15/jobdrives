package com.jobdrive.user;

import java.time.Clock;
import java.util.Optional;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.auth.otp.Channel;
import com.jobdrive.auth.otp.Destination;
import com.jobdrive.common.ApiException;

@Service
public class UserService {

	private final UserRepository users;
	private final Clock clock;

	UserService(UserRepository users, Clock clock) {
		this.users = users;
		this.clock = clock;
	}

	@Transactional(readOnly = true)
	public Optional<User> findByDestination(Destination d) {
		return d.channel() == Channel.SMS ? users.findByPhone(d.value()) : users.findByEmail(d.value());
	}

	/**
	 * Called after a successful OTP: returns the seeker for this phone or email, creating one
	 * on first sign-in. Staff accounts can never be reached this way (D-16).
	 */
	@Transactional
	public User signInSeeker(Destination d) {
		User user = findByDestination(d).orElseGet(() -> users.save(d.channel() == Channel.SMS
				? User.seeker(d.value(), null, clock.instant())
				: User.seeker(null, d.value(), clock.instant())));
		if (user.getRole().isStaff()) {
			throw new ApiException(HttpStatus.FORBIDDEN, "STAFF_USE_PASSWORD",
					"This account signs in with a password. Use the recruiter and admin sign-in.");
		}
		ensureActive(user);
		if (d.channel() == Channel.EMAIL) {
			user.markEmailVerified(clock.instant());
		}
		user.recordLogin(clock.instant());
		return user;
	}

	@Transactional(readOnly = true)
	public User getActive(UUID id) {
		User user = users.findById(id).orElseThrow(UserService::sessionEnded);
		ensureActive(user);
		return user;
	}

	@Transactional
	public void recordLogin(UUID id) {
		users.findById(id).ifPresent(u -> u.recordLogin(clock.instant()));
	}

	public static void ensureActive(User user) {
		if (user.getStatus() == UserStatus.DELETED) {
			throw sessionEnded();
		}
		if (!user.isActive()) {
			throw new ApiException(HttpStatus.FORBIDDEN, "ACCOUNT_DISABLED",
					"This account is disabled. Contact the recruitment team if you think this is a mistake.");
		}
	}

	private static ApiException sessionEnded() {
		return new ApiException(HttpStatus.UNAUTHORIZED, "REFRESH_INVALID", "Your session has ended. Please sign in again.");
	}

}
