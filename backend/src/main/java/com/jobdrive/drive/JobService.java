package com.jobdrive.drive;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.common.FieldErrorsException;
import com.jobdrive.seeker.ReferenceData;
import com.jobdrive.seeker.ReferenceData.Kind;

/**
 * Posting and editing job openings (D-84). Everything after that (publish, close, reopen, delete,
 * applicants, messages) goes through the drive endpoints.
 */
@Service
public class JobService {

	/** A job has no seat limit; this only bounds the applicant list. */
	static final int MAX_APPLICANTS = 5000;

	private final DriveStore store;
	private final DriveService drives;
	private final ReferenceData refs;
	private final AuditService audit;
	private final Clock clock;

	JobService(DriveStore store, DriveService drives, ReferenceData refs, AuditService audit, Clock clock) {
		this.store = store;
		this.drives = drives;
		this.refs = refs;
		this.audit = audit;
		this.clock = clock;
	}

	@Transactional
	public DriveView create(UUID recruiterId, JobInput raw) {
		JobInput in = tidy(raw);
		DriveInput.RoleInput role = role(in);
		validate(in, role);
		UUID id = UUID.randomUUID();
		store.insertJob(id, drives.companyOf(recruiterId), recruiterId, in, closesAt(in.closesOn()), MAX_APPLICANTS,
				DriveService.ZONE, clock.instant());
		store.replaceRoles(id, List.of(role));
		audit.record(new Actor(recruiterId, "RECRUITER"), "JOB_CREATED", "DRIVE", id, null, summary(in));
		return store.view(id).orElseThrow();
	}

	@Transactional
	public DriveView update(UUID recruiterId, UUID jobId, JobInput raw) {
		DriveStore.DriveRow d = drives.owned(recruiterId, jobId, true);
		if (!d.isJob()) {
			throw DriveService.notFound();
		}
		JobInput in = tidy(raw);
		DriveInput.RoleInput role = role(in);
		validate(in, role);
		DriveView before = store.view(jobId).orElseThrow();
		boolean published = !"DRAFT".equals(d.status());
		if (published && !DriveService.sameRequirements(before.roles().getFirst(), role)) {
			throw new ApiException(HttpStatus.CONFLICT, "ROLES_LOCKED",
					"Skills and eligibility can't change once a job is published. Close it and post a new one.");
		}
		store.updateJob(jobId, in, closesAt(in.closesOn()), clock.instant());
		if (published) {
			// Keeps the role row that applications point to.
			store.renameRole(before.roles().getFirst().id(), in.title(), in.openings());
		}
		else {
			store.replaceRoles(jobId, List.of(role));
		}
		Actor actor = new Actor(recruiterId, "RECRUITER");
		audit.record(actor, "JOB_UPDATED", "DRIVE", jobId,
				Map.of("title", before.title(), "closesOn", before.date().toString()), summary(in));
		// A later closing date opens a job that had closed on its date.
		if ("CLOSED".equals(d.status()) && "CUTOFF".equals(d.closeReason())) {
			drives.changeStatus(actor, jobId, "OPEN", null, "DRIVE_REOPENED");
		}
		return store.view(jobId).orElseThrow();
	}

	/** The last minute of the closing day, so the date shown is the last day to apply. */
	private static Instant closesAt(LocalDate day) {
		return day.atTime(23, 59).atZone(ZoneId.of(DriveService.ZONE)).toInstant();
	}

	private static JobInput tidy(JobInput in) {
		String city = in.city() == null || in.city().isBlank() ? null : in.city().strip();
		return new JobInput(in.title().strip().replaceAll(" {2,}", " "), in.description().strip(), in.employmentType(),
				in.workMode(), city, in.salary() == null ? "" : in.salary().strip(), in.closesOn(), in.openings(),
				in.minExperienceMonths(), in.minPct(), in.degrees(), in.branches(), in.batchYears(), in.requiredSkills(),
				in.preferredSkills());
	}

	private static DriveInput.RoleInput role(JobInput in) {
		return DriveService.normalise(new DriveInput.RoleInput(in.title(), "", in.openings(), in.minExperienceMonths(),
				in.minPct(), in.degrees(), in.branches(), in.batchYears(), in.requiredSkills(), in.preferredSkills()));
	}

	private void validate(JobInput in, DriveInput.RoleInput role) {
		Map<String, String> errors = new LinkedHashMap<>();
		if (in.city() == null) {
			if (in.workMode() != JobInput.WorkMode.REMOTE) {
				errors.put("city", "Choose the city");
			}
		}
		else if (!refs.isActive(Kind.CITY, in.city())) {
			errors.put("city", "Choose a city from the list");
		}
		LocalDate today = clock.instant().atZone(ZoneId.of(DriveService.ZONE)).toLocalDate();
		if (!closesAt(in.closesOn()).isAfter(clock.instant())) {
			errors.put("closesOn", "Choose today or a later date");
		}
		else if (in.closesOn().isAfter(today.plusYears(1))) {
			errors.put("closesOn", "A job can stay open for up to a year");
		}
		drives.checkRole(errors, "", role);
		if (!errors.isEmpty()) {
			throw new FieldErrorsException(errors);
		}
	}

	private static Map<String, Object> summary(JobInput in) {
		Map<String, Object> m = new LinkedHashMap<>();
		m.put("title", in.title());
		m.put("employmentType", in.employmentType().name());
		m.put("workMode", in.workMode().name());
		m.put("city", in.city());
		m.put("closesOn", in.closesOn().toString());
		m.put("openings", in.openings());
		return m;
	}

}
