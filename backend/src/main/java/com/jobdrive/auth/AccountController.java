package com.jobdrive.auth;

import java.util.Map;
import java.util.UUID;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.config.PlatformProperties;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Sign-up, email confirmation, password reset and Google sign-in (D-71). See docs/api.md#accounts. */
@RestController
class AccountController {

	private final AccountService accounts;
	private final MeAssembler me;
	private final PlatformProperties platform;

	AccountController(AccountService accounts, MeAssembler me, PlatformProperties platform) {
		this.accounts = accounts;
		this.me = me;
		this.platform = platform;
	}

	record SignUp(@NotNull(message = "Choose an account type") AccountService.AccountType accountType,
			@NotBlank(message = "Enter your name") @Size(max = 80) String name,
			@NotBlank(message = "Enter your email") @Size(max = 254) String email,
			@NotBlank(message = "Choose a password") @Size(max = 200) String password) {
	}

	record EmailOnly(@NotBlank(message = "Enter your email") @Size(max = 254) String email) {
	}

	record CodeCheck(@NotNull UUID challengeId,
			@NotBlank(message = "Enter the 6-digit code")
			@Pattern(regexp = "^\\s*\\d{6}\\s*$", message = "The code has 6 digits") String code) {
	}

	record Reset(@NotNull UUID challengeId,
			@NotBlank(message = "Enter the 6-digit code")
			@Pattern(regexp = "^\\s*\\d{6}\\s*$", message = "The code has 6 digits") String code,
			@NotBlank(message = "Choose a new password") @Size(max = 200) String newPassword) {
	}

	record GoogleSignIn(@NotBlank @Size(max = 4096) String idToken, AccountService.AccountType accountType) {
	}

	/** What the sign-in screen may offer. Public. */
	record SiteConfig(String googleClientId, boolean emailCodes, boolean googleDrive) {
	}

	@GetMapping("/api/v1/public/config")
	SiteConfig config() {
		var g = platform.google();
		return new SiteConfig(g.signInEnabled() ? g.clientId() : null, accounts.emailCodesEnabled(), g.driveEnabled());
	}

	/** 201 with a session, or 202 with the code we emailed when the address must be confirmed first. */
	@PostMapping("/api/v1/auth/signup")
	ResponseEntity<?> signUp(@Valid @RequestBody SignUp body, HttpServletRequest req) {
		var r = accounts.signUp(body.accountType(), body.name(), body.email(), body.password(), req.getRemoteAddr());
		if (r.session() != null) {
			return ResponseEntity.status(201).body(me.session(r.session()));
		}
		return ResponseEntity.accepted()
			.body(Map.of("verificationRequired", true, "challengeId", r.challengeId(), "email", r.email()));
	}

	@PostMapping("/api/v1/auth/email/resend")
	ResponseEntity<?> resend(@Valid @RequestBody EmailOnly body, HttpServletRequest req) {
		return ResponseEntity.accepted()
			.body(Map.of("challengeId", accounts.resendVerification(body.email(), req.getRemoteAddr())));
	}

	@PostMapping("/api/v1/auth/email/verify")
	SessionResponse verify(@Valid @RequestBody CodeCheck body, HttpServletRequest req) {
		return me.session(accounts.verifyEmail(body.challengeId(), body.code(), req.getRemoteAddr()));
	}

	@PostMapping("/api/v1/auth/password/forgot")
	ResponseEntity<?> forgot(@Valid @RequestBody EmailOnly body, HttpServletRequest req) {
		return ResponseEntity.accepted()
			.body(Map.of("challengeId", accounts.forgotPassword(body.email(), req.getRemoteAddr())));
	}

	@PostMapping("/api/v1/auth/password/reset")
	SessionResponse reset(@Valid @RequestBody Reset body, HttpServletRequest req) {
		return me.session(accounts.resetPassword(body.challengeId(), body.code(), body.newPassword(),
				req.getRemoteAddr()));
	}

	@PostMapping("/api/v1/auth/google")
	SessionResponse google(@Valid @RequestBody GoogleSignIn body, HttpServletRequest req) {
		return me.session(accounts.google(body.idToken(), body.accountType(), req.getRemoteAddr()));
	}

}
