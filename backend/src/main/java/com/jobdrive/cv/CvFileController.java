package com.jobdrive.cv;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Serves CVs kept in the database, only through a signed, expiring link (D-68). */
@RestController
@ConditionalOnProperty(name = "jobdrive.storage.type", havingValue = "DATABASE")
class CvFileController {

	static final String PATH = "/api/v1/files/cv";

	private final DbCvStorage storage;

	CvFileController(DbCvStorage storage) {
		this.storage = storage;
	}

	@GetMapping(PATH)
	ResponseEntity<byte[]> file(@RequestParam("k") String key, @RequestParam("n") String name,
			@RequestParam("e") long expires, @RequestParam("s") String signature) {
		return storage.open(key, name, expires, signature)
			.map(b -> ResponseEntity.ok()
				.contentType(MediaType.parseMediaType(b.contentType()))
				.header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.inline().filename(name).build().toString())
				.header("X-Content-Type-Options", "nosniff")
				.cacheControl(CacheControl.noStore())
				.body(b.bytes()))
			// Same answer for a wrong, expired or deleted link.
			.orElseGet(() -> ResponseEntity.notFound().build());
	}

}
