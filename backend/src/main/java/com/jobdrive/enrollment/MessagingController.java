package com.jobdrive.enrollment;

import java.util.List;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

@RestController
class MessagingController {

	private final MessagingService messaging;

	MessagingController(MessagingService messaging) {
		this.messaging = messaging;
	}

	record Text(@NotBlank(message = "Write a message") @Size(max = 1000, message = "Keep it under 1000 characters") String body) {
	}

	@PostMapping("/api/v1/recruiter/drives/{driveId}/announcements")
	@ResponseStatus(HttpStatus.CREATED)
	MessagingService.Announcement announce(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId,
			@Valid @RequestBody Text t) {
		return messaging.announce(id(jwt), driveId, t.body());
	}

	@GetMapping("/api/v1/recruiter/drives/{driveId}/announcements")
	List<MessagingService.Announcement> recruiterAnnouncements(@AuthenticationPrincipal Jwt jwt,
			@PathVariable UUID driveId) {
		return messaging.forRecruiter(id(jwt), driveId);
	}

	@GetMapping("/api/v1/seeker/drives/{driveId}/announcements")
	List<MessagingService.Announcement> seekerAnnouncements(@AuthenticationPrincipal Jwt jwt,
			@PathVariable UUID driveId) {
		return messaging.forSeeker(id(jwt), driveId);
	}

	@GetMapping("/api/v1/seeker/enrollments/{enrollmentId}/messages")
	MessagingService.Thread seekerThread(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		return messaging.seekerThread(id(jwt), enrollmentId);
	}

	@PostMapping("/api/v1/seeker/enrollments/{enrollmentId}/messages")
	MessagingService.Thread seekerPost(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId,
			@Valid @RequestBody Text t) {
		return messaging.postAsSeeker(id(jwt), enrollmentId, t.body());
	}

	@GetMapping("/api/v1/recruiter/enrollments/{enrollmentId}/messages")
	MessagingService.Thread recruiterThread(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		return messaging.recruiterThread(id(jwt), enrollmentId);
	}

	@PostMapping("/api/v1/recruiter/enrollments/{enrollmentId}/messages")
	MessagingService.Thread recruiterPost(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId,
			@Valid @RequestBody Text t) {
		return messaging.postAsRecruiter(id(jwt), enrollmentId, t.body());
	}

	private static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
