package com.jobdrive.enrollment;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.cv.CvService;
import com.jobdrive.drive.SeekerDriveService;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

@RestController
class EnrollmentController {

	private final EnrollmentService enrollments;
	private final EnrollmentQueries queries;
	private final SeekerDriveService seekerDrives;
	private final CvService cvs;
	private final AuditService audit;

	EnrollmentController(EnrollmentService enrollments, EnrollmentQueries queries, SeekerDriveService seekerDrives,
			CvService cvs, AuditService audit) {
		this.enrollments = enrollments;
		this.queries = queries;
		this.seekerDrives = seekerDrives;
		this.cvs = cvs;
		this.audit = audit;
	}

	record RoleChoice(@NotNull(message = "Choose a role") UUID roleId) {
	}

	// ----- seeker

	@PostMapping("/api/v1/seeker/drives/{driveId}/enroll")
	SeekerDriveService.SeekerDrive enroll(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId,
			@Valid @RequestBody RoleChoice c) {
		enrollments.enroll(id(jwt), driveId, c.roleId());
		return seekerDrives.one(id(jwt), driveId);
	}

	@PostMapping("/api/v1/seeker/drives/{driveId}/waitlist")
	SeekerDriveService.SeekerDrive waitlist(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId,
			@Valid @RequestBody RoleChoice c) {
		enrollments.joinWaitlist(id(jwt), driveId, c.roleId());
		return seekerDrives.one(id(jwt), driveId);
	}

	@GetMapping("/api/v1/seeker/enrollments")
	List<EnrollmentQueries.Mine> mine(@AuthenticationPrincipal Jwt jwt) {
		return queries.mine(id(jwt));
	}

	@PostMapping("/api/v1/seeker/enrollments/{enrollmentId}/withdraw")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void withdraw(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		enrollments.withdraw(id(jwt), enrollmentId);
	}

	@PostMapping("/api/v1/seeker/enrollments/{enrollmentId}/reconfirm")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void reconfirm(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		enrollments.reconfirm(id(jwt), enrollmentId);
	}

	// ----- recruiter

	@GetMapping("/api/v1/recruiter/drives/{driveId}/enrollments")
	EnrollmentQueries.Roster roster(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return queries.roster(id(jwt), driveId);
	}

	@PostMapping("/api/v1/recruiter/enrollments/{enrollmentId}/approve")
	EnrollmentQueries.Enrollee approve(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		enrollments.approve(id(jwt), enrollmentId);
		return queries.enrollee(enrollmentId).orElseThrow();
	}

	@PostMapping("/api/v1/recruiter/enrollments/{enrollmentId}/reject")
	EnrollmentQueries.Enrollee reject(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		enrollments.reject(id(jwt), enrollmentId);
		return queries.enrollee(enrollmentId).orElseThrow();
	}

	record OverrideRequest(@Min(0) @Max(100) Integer scoreOverride, @Size(max = 300) String reason, Boolean shortlisted,
			Boolean clearOverride) {
	}

	@PatchMapping("/api/v1/recruiter/enrollments/{enrollmentId}")
	EnrollmentQueries.Enrollee override(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId,
			@Valid @RequestBody OverrideRequest r) {
		enrollments.override(id(jwt), enrollmentId,
				new EnrollmentService.Override(r.scoreOverride(), r.reason(), r.shortlisted(), Boolean.TRUE.equals(r.clearOverride())));
		return queries.enrollee(enrollmentId).orElseThrow();
	}

	/** A 5-minute link to the enrollee's CV, for recruiters of the drive only (brief: security). */
	@GetMapping("/api/v1/recruiter/enrollments/{enrollmentId}/cv-url")
	@Transactional
	CvService.SignedUrl cvUrl(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId) {
		enrollments.forRecruiter(id(jwt), enrollmentId);
		UUID seeker = queries.seekerOf(enrollmentId)
			.orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "CV_NOT_FOUND", "This candidate has no CV."));
		CvService.SignedUrl url = cvs.signedUrl(seeker);
		audit.record(new Actor(id(jwt), "RECRUITER"), "CV_VIEWED", "ENROLLMENT", enrollmentId, null,
				Map.of("seekerId", seeker));
		return url;
	}

	private static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

}
