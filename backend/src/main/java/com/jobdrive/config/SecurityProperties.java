package com.jobdrive.config;

import java.util.List;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * Secrets come from the environment only (see infra/.env.example). Startup fails fast if
 * they are missing or too short.
 *
 * @param jwtSecret HS256 signing key for access tokens
 * @param otpPepper server-side secret mixed into OTP hashes, so a leaked table can't be brute-forced offline
 * @param corsAllowedOriginPatterns web origins allowed to call the API (the Flutter web app)
 */
@Validated
@ConfigurationProperties(prefix = "jobdrive.security")
public record SecurityProperties(
		@NotBlank @Size(min = 32, message = "must be at least 32 characters") String jwtSecret,
		@NotBlank @Size(min = 32, message = "must be at least 32 characters") String otpPepper,
		@NotEmpty List<String> corsAllowedOriginPatterns) {
}
