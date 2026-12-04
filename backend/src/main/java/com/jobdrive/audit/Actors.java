package com.jobdrive.audit;

import java.util.UUID;

import org.springframework.security.oauth2.jwt.Jwt;

import com.jobdrive.config.SecurityConfig;

public final class Actors {

	private Actors() {
	}

	/** The signed-in caller, for audit entries. */
	public static AuditService.Actor from(Jwt jwt) {
		return new AuditService.Actor(UUID.fromString(jwt.getSubject()), jwt.getClaimAsString(SecurityConfig.ROLE_CLAIM));
	}

}
