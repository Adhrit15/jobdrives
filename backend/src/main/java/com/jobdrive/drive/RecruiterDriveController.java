package com.jobdrive.drive;

import java.util.List;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import jakarta.validation.Valid;

@RestController
@RequestMapping("/api/v1/recruiter/drives")
class RecruiterDriveController {

	private final DriveService drives;

	RecruiterDriveController(DriveService drives) {
		this.drives = drives;
	}

	@GetMapping
	List<DriveView> mine(@AuthenticationPrincipal Jwt jwt) {
		return drives.mine(id(jwt));
	}

	@PostMapping
	@ResponseStatus(HttpStatus.CREATED)
	DriveView create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody DriveInput in) {
		return drives.create(id(jwt), in);
	}

	@GetMapping("/{driveId}")
	DriveView get(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return drives.get(id(jwt), driveId);
	}

	@PutMapping("/{driveId}")
	DriveView update(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId, @Valid @RequestBody DriveInput in) {
		return drives.update(id(jwt), driveId, in);
	}

	@PostMapping("/{driveId}/publish")
	DriveView publish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return drives.publish(id(jwt), driveId);
	}

	@PostMapping("/{driveId}/close")
	DriveView close(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return drives.close(id(jwt), driveId);
	}

	@PostMapping("/{driveId}/reopen")
	DriveView reopen(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return drives.reopen(id(jwt), driveId);
	}

	@DeleteMapping("/{driveId}")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void delete(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		drives.deleteDraft(id(jwt), driveId);
	}

	static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
