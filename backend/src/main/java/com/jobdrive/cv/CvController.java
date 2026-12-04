package com.jobdrive.cv;

import java.io.IOException;
import java.util.List;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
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
import org.springframework.web.multipart.MultipartFile;

import com.jobdrive.taxonomy.Taxonomy;

import jakarta.validation.constraints.NotNull;

@RestController
class CvController {

	private final CvService cvs;
	private final SkillService skills;
	private final Taxonomy taxonomy;

	CvController(CvService cvs, SkillService skills, Taxonomy taxonomy) {
		this.cvs = cvs;
		this.skills = skills;
		this.taxonomy = taxonomy;
	}

	@PostMapping(path = "/api/v1/seeker/cv", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	CvView upload(@AuthenticationPrincipal Jwt jwt, @RequestParam("file") MultipartFile file,
			@RequestParam(name = "consent", defaultValue = "false") boolean consent) throws IOException {
		return cvs.upload(id(jwt), file.getOriginalFilename(), file.getBytes(), consent);
	}

	@GetMapping("/api/v1/seeker/cv")
	CvView cv(@AuthenticationPrincipal Jwt jwt) {
		return cvs.find(id(jwt)).orElseThrow(CvService::notFound);
	}

	@GetMapping("/api/v1/seeker/cv/url")
	CvService.SignedUrl url(@AuthenticationPrincipal Jwt jwt) {
		return cvs.signedUrl(id(jwt));
	}

	@DeleteMapping("/api/v1/seeker/cv")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void delete(@AuthenticationPrincipal Jwt jwt) {
		cvs.delete(id(jwt));
	}

	@GetMapping("/api/v1/seeker/skills")
	List<SkillService.Tag> tags(@AuthenticationPrincipal Jwt jwt) {
		return skills.tags(id(jwt));
	}

	record TagsRequest(@NotNull List<String> codes) {
	}

	@PutMapping("/api/v1/seeker/skills")
	List<SkillService.Tag> setTags(@AuthenticationPrincipal Jwt jwt, @jakarta.validation.Valid @RequestBody TagsRequest req) {
		return skills.setTags(id(jwt), req.codes());
	}

	record SkillOption(String code, String name, String category) {
	}

	/** The whole taxonomy, for skill pickers (seekers' tags, recruiters' role skills). */
	@GetMapping("/api/v1/reference/skills")
	List<SkillOption> taxonomy() {
		return taxonomy.skills().stream().map(s -> new SkillOption(s.code(), s.name(), s.category())).toList();
	}

	private static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
