package com.jobdrive.company;

import java.util.List;
import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.user.MeResponse.Membership;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Company membership for recruiters, and the team page for company admins (D-72). See docs/api.md#companies. */
@RestController
@RequestMapping("/api/v1/company")
class MembershipController {

	private final MembershipService members;

	MembershipController(MembershipService members) {
		this.members = members;
	}

	record Register(@NotBlank(message = "Enter the company name") @Size(max = 80) String name,
			@Size(max = 200) String website, @Size(max = 80) String displayName, @Size(max = 80) String jobTitle) {
	}

	record Join(@NotNull(message = "Choose a company") UUID companyId, @Size(max = 80) String displayName,
			@Size(max = 80) String jobTitle) {
	}

	record CompanyUpdate(@Size(max = 200) String website) {
	}

	record DecisionBody(@NotNull MembershipService.Decision decision) {
	}

	@GetMapping("/directory")
	List<MembershipService.DirectoryEntry> directory(@RequestParam(required = false) String q) {
		return members.directory(q);
	}

	@PostMapping("/register")
	Membership register(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Register b) {
		return members.register(id(jwt), b.name(), b.website(), b.displayName(), b.jobTitle());
	}

	@PostMapping("/join")
	Membership join(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Join b) {
		return members.join(id(jwt), b.companyId(), b.displayName(), b.jobTitle());
	}

	@DeleteMapping("/request")
	Membership cancel(@AuthenticationPrincipal Jwt jwt) {
		return members.cancelRequest(id(jwt));
	}

	@GetMapping("/team")
	MembershipService.Team team(@AuthenticationPrincipal Jwt jwt) {
		return members.team(id(jwt));
	}

	@PatchMapping
	MembershipService.Team update(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CompanyUpdate b) {
		return members.updateCompany(id(jwt), b.website());
	}

	@PostMapping("/team/{userId}")
	MembershipService.Member decide(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID userId,
			@Valid @RequestBody DecisionBody b) {
		return members.decide(id(jwt), userId, b.decision());
	}

	private static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
