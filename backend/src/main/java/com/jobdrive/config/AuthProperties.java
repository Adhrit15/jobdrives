package com.jobdrive.config;

import java.time.Duration;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

import com.jobdrive.common.ratelimit.RateLimit;

/** Token lifetimes, OTP rules and rate limits (D-19, D-20). Values live in application.yml. */
@Validated
@ConfigurationProperties(prefix = "jobdrive.auth")
public record AuthProperties(
		@NotNull Duration accessTokenTtl,
		@NotNull Duration refreshTokenTtl,
		@NotNull Duration otpTtl,
		@Min(1) int otpMaxAttempts,
		@NotNull @Valid Otp otp,
		@NotNull @Valid RateLimits rateLimits,
		@NotNull Bootstrap bootstrapAdmin) {

	public enum SenderType {
		/** Prints the code to the backend log. Development only; under the prod profile codes are not offered. */
		LOG,
		/** Sends through SMTP (Mailpit locally). */
		SMTP
	}

	public record Otp(@NotNull SenderType smsSender, @NotNull SenderType emailSender, @NotNull String emailFrom) {
	}

	public record RateLimits(
			@NotNull RateLimit otpPerDestination,
			@NotNull RateLimit otpPerIp,
			@NotNull RateLimit verifyPerIp,
			@NotNull RateLimit loginPerAccount,
			@NotNull RateLimit loginPerIp,
			@NotNull RateLimit signupPerIp) {
	}

	/** First admin, created at startup only when no admin exists (D-16). Blank = skip. */
	public record Bootstrap(String email, String password, String name, String companyName, String companyWebsite) {
	}

}
