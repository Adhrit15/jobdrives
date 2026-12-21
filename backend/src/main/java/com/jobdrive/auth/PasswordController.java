package com.jobdrive.auth;

import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Signed-in staff change their own password. Allowed even while a password change is required. */
@RestController
class PasswordController {

	private final AuthService auth;
	private final MeAssembler me;

	PasswordController(AuthService auth, MeAssembler me) {
		this.auth = auth;
		this.me = me;
	}

	// No current password for accounts that have none yet (Google or code sign-in, D-71).
	record PasswordChange(@Size(max = 200) String currentPassword,
			@NotBlank(message = "Enter a new password") @Size(max = 200) String newPassword) {
	}

	@PostMapping("/api/v1/me/password")
	SessionResponse change(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody PasswordChange body) {
		return me.session(auth.changePassword(UUID.fromString(jwt.getSubject()), body.currentPassword(),
				body.newPassword()));
	}

}
