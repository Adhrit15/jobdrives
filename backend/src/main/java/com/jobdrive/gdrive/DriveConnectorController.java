package com.jobdrive.gdrive;

import java.net.URI;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

/** The company's Google Drive connection (D-76). See docs/api.md#google-drive. */
@RestController
class DriveConnectorController {

	private final DriveConnectorService drive;
	private final CvDriveStorage cvDrive;

	DriveConnectorController(DriveConnectorService drive, CvDriveStorage cvDrive) {
		this.drive = drive;
		this.cvDrive = cvDrive;
	}

	@GetMapping("/api/v1/company/google-drive")
	DriveConnectorService.Status status(@AuthenticationPrincipal Jwt jwt) {
		return drive.status(me(jwt));
	}

	/** Returns Google's consent page; the app opens it in the same tab. */
	@PostMapping("/api/v1/company/google-drive/connect")
	Map<String, String> connect(@AuthenticationPrincipal Jwt jwt) {
		return Map.of("url", drive.connectUrl(me(jwt), base()));
	}

	@PostMapping("/api/v1/company/google-drive/disconnect")
	DriveConnectorService.Status disconnect(@AuthenticationPrincipal Jwt jwt) {
		return drive.disconnect(me(jwt));
	}

	@PostMapping("/api/v1/company/google-drive/copy-earlier")
	DriveConnectorService.Status copyEarlier(@AuthenticationPrincipal Jwt jwt) {
		return drive.copyEarlier(me(jwt));
	}

	/** Where the whole site keeps CV files (D-82). Under /admin, so platform admins only. */
	@GetMapping("/api/v1/admin/cv-storage")
	CvDriveStorage.Status cvStorage() {
		return cvDrive.status();
	}

	@PostMapping("/api/v1/admin/cv-storage/connect")
	Map<String, String> connectCvStorage(@AuthenticationPrincipal Jwt jwt) {
		return Map.of("url", drive.cvStorageConnectUrl(me(jwt), base()));
	}

	/** Public: Google redirects the browser here. The signed state says who connected which company. */
	@GetMapping("/api/v1/integrations/google-drive/callback")
	ResponseEntity<Void> callback(@RequestParam(required = false) String code,
			@RequestParam(required = false) String state, @RequestParam(required = false) String error) {
		String next = drive.callback(code, state, error, base());
		return ResponseEntity.status(HttpStatus.FOUND).location(URI.create(next)).build();
	}

	private static String base() {
		return ServletUriComponentsBuilder.fromCurrentContextPath().build().toUriString();
	}

	private static UUID me(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
