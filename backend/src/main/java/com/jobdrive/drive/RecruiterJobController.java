package com.jobdrive.drive;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;

/** Creating and editing job openings (D-84); the rest is shared with drives. */
@RestController
@RequestMapping("/api/v1/recruiter/jobs")
class RecruiterJobController {

	private final JobService jobs;

	RecruiterJobController(JobService jobs) {
		this.jobs = jobs;
	}

	@PostMapping
	@ResponseStatus(HttpStatus.CREATED)
	DriveView create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody JobInput in) {
		return jobs.create(RecruiterDriveController.id(jwt), in);
	}

	@PutMapping("/{jobId}")
	DriveView update(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID jobId, @Valid @RequestBody JobInput in) {
		return jobs.update(RecruiterDriveController.id(jwt), jobId, in);
	}

}
