package com.jobdrive.seeker;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;

/** The signed-in seeker's own profile and account. SEEKER only (see SecurityConfig). */
@RestController
@RequestMapping("/api/v1/seeker")
class SeekerController {

	private final SeekerProfileService profiles;
	private final SeekerAccountService accounts;

	SeekerController(SeekerProfileService profiles, SeekerAccountService accounts) {
		this.profiles = profiles;
		this.accounts = accounts;
	}

	@GetMapping("/profile")
	ProfileResponse profile(@AuthenticationPrincipal Jwt jwt) {
		return profiles.get(userId(jwt));
	}

	@PutMapping("/profile")
	ProfileResponse saveProfile(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ProfileRequest req) {
		return profiles.save(userId(jwt), req);
	}

	@DeleteMapping("/account")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void deleteAccount(@AuthenticationPrincipal Jwt jwt) {
		accounts.delete(userId(jwt));
	}

	private static UUID userId(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
