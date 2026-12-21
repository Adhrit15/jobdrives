package com.jobdrive.enrollment;

import java.nio.charset.StandardCharsets;
import java.util.UUID;

import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Check-in desk, interview assessment, results and CSV export (D-73). See docs/api.md#drive-day. */
@RestController
class DriveDayController {

	private final DriveDayService day;

	DriveDayController(DriveDayService day) {
		this.day = day;
	}

	record CheckIn(@NotNull Boolean arrived) {
	}

	record Assess(Integer rating, @Size(max = 1000) String panelNote, String outcome, @Size(max = 500) String outcomeNote,
			Boolean clearRating, Boolean clearOutcome) {
	}

	@PutMapping("/api/v1/recruiter/enrollments/{id}/check-in")
	EnrollmentQueries.Enrollee checkIn(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
			@Valid @RequestBody CheckIn b) {
		return day.checkIn(me(jwt), id, b.arrived());
	}

	@GetMapping("/api/v1/recruiter/drives/{driveId}/tokens/{token}")
	EnrollmentQueries.Enrollee byToken(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId,
			@PathVariable int token) {
		return day.byToken(me(jwt), driveId, token);
	}

	@PatchMapping("/api/v1/recruiter/enrollments/{id}/assessment")
	EnrollmentQueries.Enrollee assess(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
			@Valid @RequestBody Assess b) {
		return day.assess(me(jwt), id, new DriveDayService.Assessment(b.rating(), b.panelNote(), b.outcome(),
				b.outcomeNote(), Boolean.TRUE.equals(b.clearRating()), Boolean.TRUE.equals(b.clearOutcome())));
	}

	@GetMapping("/api/v1/recruiter/drives/{driveId}/results")
	DriveDayService.Results results(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return day.results(me(jwt), driveId);
	}

	@PostMapping("/api/v1/recruiter/drives/{driveId}/results/publish")
	DriveDayService.Results publish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return day.publish(me(jwt), driveId);
	}

	@GetMapping("/api/v1/recruiter/drives/{driveId}/export.csv")
	ResponseEntity<byte[]> export(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		byte[] body = day.csv(me(jwt), driveId).getBytes(StandardCharsets.UTF_8);
		return ResponseEntity.ok()
			.contentType(new MediaType("text", "csv", StandardCharsets.UTF_8))
			.header(HttpHeaders.CONTENT_DISPOSITION,
					ContentDisposition.attachment().filename("drive-" + driveId + ".csv").build().toString())
			.body(body);
	}

	private static UUID me(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
