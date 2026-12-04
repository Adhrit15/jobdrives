package com.jobdrive.seeker;

import java.time.Duration;

import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/** Code lists for pickers. Any signed-in user: recruiters use the same lists for eligibility. */
@RestController
class ReferenceController {

	private final ReferenceData reference;

	ReferenceController(ReferenceData reference) {
		this.reference = reference;
	}

	@GetMapping("/api/v1/reference/profile-options")
	ResponseEntity<ReferenceData.ProfileOptions> profileOptions() {
		// Lists change rarely; a short private cache saves a round trip on slow networks.
		return ResponseEntity.ok()
			.cacheControl(CacheControl.maxAge(Duration.ofHours(1)).cachePrivate())
			.body(reference.profileOptions());
	}

}
