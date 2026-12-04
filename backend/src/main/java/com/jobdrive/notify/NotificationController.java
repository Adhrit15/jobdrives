package com.jobdrive.notify;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Any signed-in user's notifications and push devices. */
@RestController
class NotificationController {

	private final NotificationService notifications;

	NotificationController(NotificationService notifications) {
		this.notifications = notifications;
	}

	@GetMapping("/api/v1/notifications")
	NotificationService.Inbox inbox(@AuthenticationPrincipal Jwt jwt, @RequestParam(defaultValue = "50") int limit) {
		return notifications.inbox(id(jwt), limit);
	}

	@PostMapping("/api/v1/notifications/read")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void readAll(@AuthenticationPrincipal Jwt jwt) {
		notifications.markAllRead(id(jwt));
	}

	record Device(@NotBlank @Size(max = 300) String token, @Pattern(regexp = "ANDROID|IOS|WEB") String platform) {
	}

	@PutMapping("/api/v1/devices")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void register(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Device d) {
		notifications.registerDevice(id(jwt), d.token(), d.platform());
	}

	@DeleteMapping("/api/v1/devices")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void forget(@AuthenticationPrincipal Jwt jwt, @RequestParam String token) {
		notifications.forgetDevice(id(jwt), token);
	}

	private static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
