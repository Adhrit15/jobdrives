package com.jobdrive.auth;

import java.time.Clock;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.util.StringUtils;

import com.jobdrive.audit.AuditService;
import com.jobdrive.auth.google.GoogleIdTokens;
import com.jobdrive.auth.otp.Channel;
import com.jobdrive.auth.otp.Destination;
import com.jobdrive.auth.otp.OtpDelivery;
import com.jobdrive.auth.otp.OtpService;
import com.jobdrive.auth.token.TokenService;
import com.jobdrive.common.ApiException;
import com.jobdrive.common.ratelimit.RateLimiter;
import com.jobdrive.company.StaffAccess;
import com.jobdrive.config.AuthProperties;
import com.jobdrive.user.PasswordPolicy;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;
import com.jobdrive.user.UserRepository;
import com.jobdrive.user.UserService;

/**
 * Self-service accounts (D-71): sign up with email and password or with Google, confirm the
 * email with a code, and reset a forgotten password. Email codes are used only when the site can
 * send email; without it, sign-up works without confirmation and resets go through an admin.
 */
@Service
public class AccountService {

	private static final Logger log = LoggerFactory.getLogger(AccountService.class);

	public enum AccountType {
		SEEKER, RECRUITER;

		Role role() {
			return this == SEEKER ? Role.SEEKER : Role.RECRUITER;
		}
	}

	/** Either a session, or the code we emailed to confirm the address first. */
	public record SignUpResult(AuthService.SignedIn session, UUID challengeId, String email) {
	}

	private final UserRepository users;
	private final PasswordEncoder passwords;
	private final OtpService otp;
	private final OtpDelivery delivery;
	private final TokenService tokens;
	private final RateLimiter limiter;
	private final AuthProperties props;
	private final GoogleIdTokens google;
	private final StaffAccess staffAccess;
	private final AuditService audit;
	private final TransactionTemplate tx;
	private final Clock clock;

	AccountService(UserRepository users, PasswordEncoder passwords, OtpService otp, OtpDelivery delivery,
			TokenService tokens, RateLimiter limiter, AuthProperties props, GoogleIdTokens google,
			StaffAccess staffAccess, AuditService audit, TransactionTemplate tx, Clock clock) {
		this.users = users;
		this.passwords = passwords;
		this.otp = otp;
		this.delivery = delivery;
		this.tokens = tokens;
		this.limiter = limiter;
		this.props = props;
		this.google = google;
		this.staffAccess = staffAccess;
		this.audit = audit;
		this.tx = tx;
		this.clock = clock;
	}

	public boolean emailCodesEnabled() {
		return delivery.canDeliver(Channel.EMAIL);
	}

	public SignUpResult signUp(AccountType type, String name, String rawEmail, String password, String ip) {
		limiter.check("signup-ip:" + ip, props.rateLimits().signupPerIp());
		Destination email = email(rawEmail);
		PasswordPolicy.check(password, email.value());
		String cleanName = name(name);
		User user = tx.execute(s -> {
			if (users.findByEmail(email.value()).isPresent()) {
				throw new ApiException(HttpStatus.CONFLICT, "EMAIL_TAKEN",
						"There's already an account with this email. Sign in, or reset your password.");
			}
			User u = users.save(User.withPassword(type.role(), email.value(), passwords.encode(password), cleanName,
					clock.instant()));
			audit.record(new AuditService.Actor(u.getId(), u.getRole().name()), "ACCOUNT_CREATED", "USER", u.getId(),
					null, Map.of("role", u.getRole().name(), "method", "PASSWORD"));
			return u;
		});
		log.info("{} account {} created with a password", user.getRole(), user.getId());
		if (emailCodesEnabled()) {
			return new SignUpResult(null, sendCode(email), email.value());
		}
		return new SignUpResult(issue(user), null, email.value());
	}

	/** After sign-up, or when sign-in said the email isn't confirmed yet. */
	public UUID resendVerification(String rawEmail, String ip) {
		requireEmailCodes();
		Destination email = email(rawEmail);
		limiter.check("otp-ip:" + ip, props.rateLimits().otpPerIp());
		limiter.check("otp-dest:" + email.value(), props.rateLimits().otpPerDestination());
		Optional<User> u = users.findByEmail(email.value());
		if (u.isEmpty() || u.get().isEmailVerified()) {
			return UUID.randomUUID(); // same answer either way: this can't be used to find accounts
		}
		return sendCode(email);
	}

	public AuthService.SignedIn verifyEmail(UUID challengeId, String code, String ip) {
		limiter.check("verify-ip:" + ip, props.rateLimits().verifyPerIp());
		Destination d = otp.verify(challengeId, code);
		User user = tx.execute(s -> {
			User u = users.findByEmail(d.value()).orElseThrow(AccountService::codeInvalid);
			UserService.ensureActive(u);
			u.markEmailVerified(clock.instant());
			u.recordLogin(clock.instant());
			return u;
		});
		return issue(user);
	}

	public UUID forgotPassword(String rawEmail, String ip) {
		requireEmailCodes();
		Destination email = email(rawEmail);
		limiter.check("otp-ip:" + ip, props.rateLimits().otpPerIp());
		limiter.check("otp-dest:" + email.value(), props.rateLimits().otpPerDestination());
		if (users.findByEmail(email.value()).filter(User::isActive).isEmpty()) {
			return UUID.randomUUID();
		}
		return sendCode(email);
	}

	public AuthService.SignedIn resetPassword(UUID challengeId, String code, String newPassword, String ip) {
		limiter.check("verify-ip:" + ip, props.rateLimits().verifyPerIp());
		Destination d = otp.verify(challengeId, code);
		User user = tx.execute(s -> {
			User u = users.findByEmail(d.value()).orElseThrow(AccountService::codeInvalid);
			UserService.ensureActive(u);
			PasswordPolicy.check(newPassword, u.getEmail());
			u.changePassword(passwords.encode(newPassword), clock.instant());
			u.markEmailVerified(clock.instant());
			tokens.revokeAll(u.getId());
			audit.record(new AuditService.Actor(u.getId(), u.getRole().name()), "PASSWORD_RESET", "USER", u.getId(),
					null, Map.of());
			return u;
		});
		staffAccess.ensureCanSignIn(user);
		return issue(user);
	}

	/**
	 * Signs in with Google, linking to an account with the same email. A new person must say
	 * whether they're looking for work or hiring: ACCOUNT_TYPE_REQUIRED carries the name and email.
	 */
	public AuthService.SignedIn google(String idToken, AccountType type, String ip) {
		limiter.check("login-ip:" + ip, props.rateLimits().loginPerIp());
		GoogleIdTokens.GoogleIdentity id = google.verify(idToken);
		if (!id.emailVerified() || !StringUtils.hasText(id.email())) {
			throw new ApiException(HttpStatus.FORBIDDEN, "GOOGLE_EMAIL_UNVERIFIED",
					"Your Google account's email isn't verified. Verify it with Google, or use email and password.");
		}
		String email = id.email().strip().toLowerCase(Locale.ROOT);
		User user = tx.execute(s -> {
			Optional<User> found = users.findByGoogleSub(id.sub()).or(() -> users.findByEmail(email));
			if (found.isPresent()) {
				User u = found.get();
				UserService.ensureActive(u);
				if (u.getGoogleSub() == null) {
					u.linkGoogle(id.sub(), clock.instant());
					audit.record(new AuditService.Actor(u.getId(), u.getRole().name()), "GOOGLE_LINKED", "USER",
							u.getId(), null, Map.of());
				}
				u.recordLogin(clock.instant());
				return u;
			}
			if (type == null) {
				throw new ApiException(HttpStatus.CONFLICT, "ACCOUNT_TYPE_REQUIRED",
						"Tell us whether you're looking for a job or hiring.").with("email", email)
					.with("name", id.name() == null ? "" : id.name());
			}
			User u = users.save(User.withGoogle(type.role(), email, id.sub(), name(id.name() == null ? email : id.name()),
					clock.instant()));
			audit.record(new AuditService.Actor(u.getId(), u.getRole().name()), "ACCOUNT_CREATED", "USER", u.getId(),
					null, Map.of("role", u.getRole().name(), "method", "GOOGLE"));
			return u;
		});
		staffAccess.ensureCanSignIn(user);
		log.info("{} {} signed in with Google", user.getRole(), user.getId());
		return issue(user);
	}

	private AuthService.SignedIn issue(User user) {
		return new AuthService.SignedIn(tokens.issue(user), user);
	}

	private UUID sendCode(Destination email) {
		OtpService.Issued issued = otp.issue(email);
		delivery.deliver(email, issued.code());
		return issued.challenge().getId();
	}

	private void requireEmailCodes() {
		if (!emailCodesEnabled()) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "CODES_UNAVAILABLE",
					"This site can't send email yet. Ask your company admin or the site admin to reset your password.");
		}
	}

	private static Destination email(String raw) {
		return Destination.parse(raw)
			.filter(d -> d.channel() == Channel.EMAIL)
			.orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, "EMAIL_INVALID", "Enter a valid email address."));
	}

	private static String name(String raw) {
		String n = raw == null ? "" : raw.strip().replaceAll("\\s+", " ");
		if (n.isEmpty()) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "NAME_REQUIRED", "Enter your name.");
		}
		return n.length() > 80 ? n.substring(0, 80) : n;
	}

	private static ApiException codeInvalid() {
		return new ApiException(HttpStatus.BAD_REQUEST, OtpService.INVALID_CODE,
				"That code is wrong or has expired. Check it, or ask for a new code.");
	}

}
