package com.jobdrive.company;

import java.util.List;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.audit.Actors;
import com.jobdrive.audit.AuditService;
import com.jobdrive.user.UserStatus;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** ADMIN only (enforced by the /api/v1/admin/** route guard). See docs/api.md#admin. */
@RestController
@RequestMapping("/api/v1/admin")
class AdminController {

	private final AdminService admin;
	private final AuditService audit;
	private final MembershipService members;

	AdminController(AdminService admin, AuditService audit, MembershipService members) {
		this.admin = admin;
		this.audit = audit;
		this.members = members;
	}

	/** Approve or reject a company that registered itself (D-72). */
	@PostMapping("/companies/{id}/approve")
	List<CompanyView> approveCompany(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
		members.decideCompany(Actors.from(jwt), id, true);
		return admin.listCompanies();
	}

	@PostMapping("/companies/{id}/reject")
	List<CompanyView> rejectCompany(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
		members.decideCompany(Actors.from(jwt), id, false);
		return admin.listCompanies();
	}

	/** Any recruiter's join request or membership, when their company has no admin to decide. */
	@PostMapping("/recruiters/{id}/membership")
	MembershipService.Member decideMember(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
			@Valid @RequestBody MembershipController.DecisionBody body) {
		return members.decide(UUID.fromString(jwt.getSubject()), id, body.decision());
	}

	record CompanyCreate(@NotBlank(message = "Enter the company name") @Size(max = 80) String name) {
	}

	record CompanyUpdate(@Size(max = 80) String name, Boolean active) {
	}

	record RecruiterCreate(@NotNull(message = "Choose a company") UUID companyId,
			@NotBlank(message = "Enter the recruiter's name") @Size(max = 80) String displayName,
			@NotBlank(message = "Enter the recruiter's work email") @Size(max = 254) String email) {
	}

	record RecruiterStatusUpdate(@NotNull UserStatus status) {
	}

	@GetMapping("/companies")
	List<CompanyView> companies() {
		return admin.listCompanies();
	}

	@PostMapping("/companies")
	@ResponseStatus(HttpStatus.CREATED)
	CompanyView createCompany(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CompanyCreate body) {
		return admin.createCompany(Actors.from(jwt), body.name());
	}

	@PatchMapping("/companies/{id}")
	CompanyView updateCompany(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
			@Valid @RequestBody CompanyUpdate body) {
		return admin.updateCompany(Actors.from(jwt), id, body.name(), body.active());
	}

	@GetMapping("/recruiters")
	List<RecruiterView> recruiters(@RequestParam(required = false) UUID companyId) {
		return admin.listRecruiters(companyId);
	}

	/** The response's temporaryPassword is shown once; give it to the recruiter securely. */
	@PostMapping("/recruiters")
	@ResponseStatus(HttpStatus.CREATED)
	AdminService.CreatedRecruiter createRecruiter(@AuthenticationPrincipal Jwt jwt,
			@Valid @RequestBody RecruiterCreate body) {
		return admin.createRecruiter(Actors.from(jwt), body.companyId(), body.displayName(), body.email());
	}

	@PatchMapping("/recruiters/{id}")
	RecruiterView updateRecruiter(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
			@Valid @RequestBody RecruiterStatusUpdate body) {
		return admin.setRecruiterStatus(Actors.from(jwt), id, body.status());
	}

	@PostMapping("/recruiters/{id}/reset-password")
	AdminService.CreatedRecruiter resetPassword(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
		return admin.resetRecruiterPassword(Actors.from(jwt), id);
	}

	@GetMapping("/audit")
	AuditService.Page auditLog(@RequestParam(required = false) String entityType,
			@RequestParam(required = false) String entityId, @RequestParam(required = false) UUID actorId,
			@RequestParam(required = false) Long before, @RequestParam(defaultValue = "50") int limit) {
		return audit.search(entityType, entityId, actorId, before, limit);
	}

}
