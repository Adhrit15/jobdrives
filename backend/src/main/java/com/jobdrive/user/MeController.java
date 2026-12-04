package com.jobdrive.user;

import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.auth.MeAssembler;

@RestController
class MeController {

	private final UserService users;
	private final MeAssembler me;

	MeController(UserService users, MeAssembler me) {
		this.users = users;
		this.me = me;
	}

	@GetMapping("/api/v1/me")
	MeResponse me(@AuthenticationPrincipal Jwt jwt) {
		return me.of(users.getActive(UUID.fromString(jwt.getSubject())));
	}

}
