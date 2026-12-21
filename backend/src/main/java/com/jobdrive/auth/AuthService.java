package com.jobdrive.auth;

import java.util.Optional;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;

import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import com.jobdrive.auth.otp.Destination;
import com.jobdrive.auth.otp.OtpDelivery;
import com.jobdrive.auth.otp.OtpService;
import com.jobdrive.auth.token.TokenPair;
import com.jobdrive.auth.token.TokenService;
import com.jobdrive.common.ApiException;
import com.jobdrive.common.ratelimit.RateLimiter;
import com.jobdrive.company.StaffAccess;
import com.jobdrive.config.AuthProperties;
import com.jobdrive.user.User;
import com.jobdrive.user.UserService;

/**
 * Sign-in flows. Deliberately not @Transactional: each step commits on its own, so a failed
 * OTP attempt or a detected refresh-token reuse is recorded even though the request fails.
 */
@Service
public class AuthService {

	private static final Logger log = LoggerFactory.getLogger(AuthService.class);

	private final OtpService otp;
	private final OtpDelivery delivery;
	private final UserService users;
	private final TokenService tokens;
	private final PasswordEncoder passwords;
	private final RateLimiter limiter;
	private final AuthProperties props;
	private final StaffAccess staffAccess;
	private final PasswordChangeService passwordChange;
	/** Compared against when the email is unknown, so response time doesn't reveal which emails exist. */
	private final String dummyHash;

	AuthService(OtpService otp, OtpDelivery delivery, UserService users, TokenService tokens,
			PasswordEncoder passwords, RateLimiter limiter, AuthProperties props, StaffAccess staffAccess,
			PasswordChangeService passwordChange) {
		this.otp = otp;
		this.delivery = delivery;
		this.users = users;
		this.tokens = tokens;
		this.passwords = passwords;
		this.limiter = limiter;
		this.props = props;
		this.staffAccess = staffAccess;
		this.passwordChange = passwordChange;
		this.dummyHash = passwords.encode(UUID.randomUUID().toString());
	}

	public record OtpRequested(UUID challengeId, String channel, long expiresInSeconds) {
	}

	public record SignedIn(TokenPair tokens, User user) {
	}

	public OtpRequested requestOtp(String rawDestination, String clientIp) {
		Destination d = Destination.parse(rawDestination).orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST,
				"DESTINATION_INVALID", "Enter a valid 10-digit mobile number or an email address."));
		if (!delivery.canDeliver(d.channel())) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "CODES_UNAVAILABLE", d.channel().name().equals("SMS")
					? "Codes by SMS aren't available. Sign in with your email instead."
					: "Codes by email aren't available yet. Sign in with your password or Google.");
		}
		limiter.check("otp-ip:" + clientIp, props.rateLimits().otpPerIp());
		limiter.check("otp-dest:" + d.value(), props.rateLimits().otpPerDestination());

		Optional<User> existing = users.findByDestination(d);
		if (existing.isPresent() && (existing.get().getRole().isStaff() || !existing.get().isActive())) {
			// Same response as a real send, so the endpoint can't be used to find staff accounts.
			log.info("OTP not sent to {}: staff or inactive account", d.masked());
			return new OtpRequested(UUID.randomUUID(), d.channel().name(), props.otpTtl().toSeconds());
		}
		OtpService.Issued issued = otp.issue(d);
		delivery.deliver(d, issued.code());
		return new OtpRequested(issued.challenge().getId(), d.channel().name(), props.otpTtl().toSeconds());
	}

	public SignedIn verifyOtp(UUID challengeId, String code, String clientIp) {
		limiter.check("verify-ip:" + clientIp, props.rateLimits().verifyPerIp());
		Destination d = otp.verify(challengeId, code);
		User user = users.signInSeeker(d);
		log.info("Seeker {} signed in by OTP ({})", user.getId(), d.channel());
		return new SignedIn(tokens.issue(user), user);
	}

	/** Email + password sign-in for every role (D-71). */
	public SignedIn login(String email, String password, String clientIp) {
		String normalised = email == null ? "" : email.strip().toLowerCase(java.util.Locale.ROOT);
		limiter.check("login-ip:" + clientIp, props.rateLimits().loginPerIp());
		limiter.check("login-acct:" + normalised, props.rateLimits().loginPerAccount());

		Optional<User> found = Destination.parse(normalised).flatMap(users::findByDestination);
		String hash = found.map(User::getPasswordHash).orElse(null);
		boolean matches = passwords.matches(password == null ? "" : password, hash == null ? dummyHash : hash);
		User user = found.filter(u -> matches && hash != null)
			.orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "LOGIN_FAILED", "Wrong email or password."));
		UserService.ensureActive(user);
		if (!user.isEmailVerified() && delivery.canDeliver(com.jobdrive.auth.otp.Channel.EMAIL)) {
			throw new ApiException(HttpStatus.FORBIDDEN, "EMAIL_NOT_VERIFIED",
					"Confirm your email first. We can send you a new code.").with("email", user.getEmail());
		}
		staffAccess.ensureCanSignIn(user);
		users.recordLogin(user.getId());
		log.info("{} {} signed in by password", user.getRole(), user.getId());
		return new SignedIn(tokens.issue(user), user);
	}

	public SignedIn refresh(String refreshToken) {
		TokenService.Rotation rotation = tokens.rotate(refreshToken);
		User user = users.getActive(rotation.userId());
		staffAccess.ensureCanSignIn(user);
		return new SignedIn(tokens.issueInFamily(user, rotation.familyId()), user);
	}

	public SignedIn changePassword(UUID userId, String currentPassword, String newPassword) {
		limiter.check("password-change:" + userId, props.rateLimits().loginPerAccount());
		PasswordChangeService.Changed changed = passwordChange.change(userId, currentPassword, newPassword);
		log.info("{} {} changed their password", changed.user().getRole(), userId);
		return new SignedIn(changed.tokens(), changed.user());
	}

	public void logout(String refreshToken) {
		tokens.revoke(refreshToken);
	}

}
