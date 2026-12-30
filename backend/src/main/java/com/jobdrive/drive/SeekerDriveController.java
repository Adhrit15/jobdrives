package com.jobdrive.drive;

import java.time.LocalDate;
import java.util.UUID;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
class SeekerDriveController {

	private final SeekerDriveService drives;

	SeekerDriveController(SeekerDriveService drives) {
		this.drives = drives;
	}

	@GetMapping("/api/v1/seeker/drives")
	SeekerDriveService.Browse browse(@AuthenticationPrincipal Jwt jwt, @RequestParam(required = false) String role,
			@RequestParam(required = false) String city,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
			@RequestParam(defaultValue = "false") boolean eligibleOnly,
			@RequestParam(defaultValue = "match") String sort,
			@RequestParam(defaultValue = "DRIVE") SeekerDriveService.KindFilter kind) {
		return drives.browse(UUID.fromString(jwt.getSubject()),
				new SeekerDriveService.Filters(role, city, from, to, eligibleOnly, sort, kind));
	}

	@GetMapping("/api/v1/seeker/drives/{driveId}")
	SeekerDriveService.SeekerDrive one(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return drives.one(UUID.fromString(jwt.getSubject()), driveId);
	}

}
