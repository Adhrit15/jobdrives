package com.jobdrive.config;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * Secrets come from the environment only (see infra/.env.example). Startup fails fast if
 * they are missing or too short for HS256.
 */
@Validated
@ConfigurationProperties(prefix = "jobdrive.security")
public record SecurityProperties(
		@NotBlank @Size(min = 32, message = "must be at least 32 characters") String jwtSecret) {
}
