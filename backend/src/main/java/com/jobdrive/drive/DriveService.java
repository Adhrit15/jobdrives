package com.jobdrive.drive;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.common.FieldErrorsException;
import com.jobdrive.seeker.ReferenceData;
import com.jobdrive.seeker.ReferenceData.Kind;
import com.jobdrive.taxonomy.Taxonomy;

/**
 * Recruiters' drives: create as a draft, edit, publish, close, reopen. Any recruiter of the
 * drive's company may manage it (D-54).
 */
@Service
public class DriveService {

	private static final Logger log = LoggerFactory.getLogger(DriveService.class);

	public static final String ZONE = "Asia/Kolkata";

	/** Published when a drive changes state, for live views and notifications. */
	public record DriveStateChanged(UUID driveId, String status, String closeReason) {
	}

	/**
	 * Published inside the transaction, with the drive locked, when a drive is created or its
	 * interview day changes (start, end, cap or slot size): the slots are planned again (D-70).
	 */
	public record DriveScheduleChanged(UUID driveId, UUID recruiterId) {
	}

	/** Slots shorter than this are refused when a drive is saved. */
	public static final int MIN_SLOT_MINUTES = 5;

	/** Default people per interview slot. */
	public static final int DEFAULT_SLOT_SIZE = 10;

	private final DriveStore store;
	private final JdbcClient jdbc;
	private final ReferenceData refs;
	private final Taxonomy taxonomy;
	private final AuditService audit;
	private final ApplicationEventPublisher events;
	private final Clock clock;

	private final com.jobdrive.company.StaffAccess staffAccess;

	DriveService(DriveStore store, JdbcClient jdbc, ReferenceData refs, Taxonomy taxonomy, AuditService audit,
			ApplicationEventPublisher events, Clock clock, com.jobdrive.company.StaffAccess staffAccess) {
		this.staffAccess = staffAccess;
		this.store = store;
		this.jdbc = jdbc;
		this.refs = refs;
		this.taxonomy = taxonomy;
		this.audit = audit;
		this.events = events;
		this.clock = clock;
	}

	public static ApiException notFound() {
		return new ApiException(HttpStatus.NOT_FOUND, "DRIVE_NOT_FOUND", "That drive doesn't exist.");
	}

	/** The company this recruiter may run drives for (D-72): an approved member of an approved company. */
	public UUID companyOf(UUID recruiterId) {
		return staffAccess.activeCompanyOf(recruiterId);
	}

	/** Loads a drive the recruiter may manage, or 404 (another company's drive looks absent). */
	public DriveStore.DriveRow owned(UUID recruiterId, UUID driveId, boolean lock) {
		DriveStore.DriveRow d = (lock ? store.lock(driveId) : store.find(driveId)).orElseThrow(DriveService::notFound);
		if (!d.companyId().equals(companyOf(recruiterId))) {
			throw notFound();
		}
		return d;
	}

	@Transactional(readOnly = true)
	public List<DriveView> mine(UUID recruiterId) {
		return store.views(store.idsForCompany(companyOf(recruiterId)));
	}

	@Transactional(readOnly = true)
	public DriveView get(UUID recruiterId, UUID driveId) {
		owned(recruiterId, driveId, false);
		return store.view(driveId).orElseThrow(DriveService::notFound);
	}

	@Transactional
	public DriveView create(UUID recruiterId, DriveInput raw) {
		DriveInput in = normalise(raw);
		Instant[] times = validate(in, null);
		UUID id = UUID.randomUUID();
		Instant now = clock.instant();
		store.insert(id, companyOf(recruiterId), recruiterId, in, times[0], times[1], times[2], ZONE, now);
		store.replaceRoles(id, in.roles());
		store.replaceFaqs(id, in.faqs());
		events.publishEvent(new DriveScheduleChanged(id, recruiterId));
		audit.record(new Actor(recruiterId, "RECRUITER"), "DRIVE_CREATED", "DRIVE", id, null, summary(in));
		return store.view(id).orElseThrow();
	}

	@Transactional
	public DriveView update(UUID recruiterId, UUID driveId, DriveInput raw) {
		DriveStore.DriveRow d = owned(recruiterId, driveId, true);
		if (d.isJob()) {
			// Jobs are edited through JobService.
			throw notFound();
		}
		if ("CLOSED".equals(d.status()) && "CUTOFF".equals(d.closeReason())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_FINISHED", "This drive has already taken place.");
		}
		DriveInput in = normalise(raw);
		Instant[] times = validate(in, d);
		DriveView before = store.view(driveId).orElseThrow();
		boolean published = !"DRAFT".equals(d.status());
		if (published && !sameRoles(before, in)) {
			throw new ApiException(HttpStatus.CONFLICT, "ROLES_LOCKED",
					"Roles and eligibility can't change once a drive is published. Close it and create a new one.");
		}
		if (in.enrollmentCap() < d.activeCount()) {
			throw new FieldErrorsException(Map.of("enrollmentCap",
					"The cap can't go below the " + d.activeCount() + " people already enrolled"));
		}
		if (published && !in.approvalMode().name().equals(d.approvalMode()) && d.activeCount() > 0) {
			throw new FieldErrorsException(
					Map.of("approvalMode", "Approval mode can't change after people have enrolled"));
		}
		store.updateDetails(driveId, in, times[0], times[1], times[2], clock.instant());
		boolean scheduleChanged = !d.startsAt().equals(times[0]) || !d.endsAt().equals(times[2])
				|| d.enrollmentCap() != in.enrollmentCap() || d.slotSize() != in.slotSize();
		if (scheduleChanged) {
			events.publishEvent(new DriveScheduleChanged(driveId, recruiterId));
		}
		if (!published) {
			store.replaceRoles(driveId, in.roles());
		}
		store.replaceFaqs(driveId, in.faqs());
		audit.record(new Actor(recruiterId, "RECRUITER"), "DRIVE_UPDATED", "DRIVE", driveId, summary(before),
				summary(in));
		// A larger cap reopens a drive that had closed because it was full.
		if ("CLOSED".equals(d.status()) && "CAP_REACHED".equals(d.closeReason()) && in.enrollmentCap() > d.activeCount()) {
			changeStatus(new Actor(recruiterId, "RECRUITER"), driveId, "OPEN", null, "DRIVE_REOPENED");
		}
		return store.view(driveId).orElseThrow();
	}

	@Transactional
	public DriveView publish(UUID recruiterId, UUID driveId) {
		DriveStore.DriveRow d = owned(recruiterId, driveId, true);
		if (!"DRAFT".equals(d.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_NOT_DRAFT", "Only a draft can be published.");
		}
		if (!d.reportingAt().isAfter(clock.instant())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_IN_PAST",
					d.isJob() ? "Choose a later closing date first." : "Move the drive to a future date first.");
		}
		changeStatus(new Actor(recruiterId, "RECRUITER"), driveId, "OPEN", null, "DRIVE_PUBLISHED");
		return store.view(driveId).orElseThrow();
	}

	@Transactional
	public DriveView close(UUID recruiterId, UUID driveId) {
		DriveStore.DriveRow d = owned(recruiterId, driveId, true);
		if (!d.isOpen()) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_NOT_OPEN", "Only an open drive can be closed.");
		}
		changeStatus(new Actor(recruiterId, "RECRUITER"), driveId, "CLOSED", "MANUAL", "DRIVE_CLOSED");
		return store.view(driveId).orElseThrow();
	}

	@Transactional
	public DriveView reopen(UUID recruiterId, UUID driveId) {
		DriveStore.DriveRow d = owned(recruiterId, driveId, true);
		if (d.isJob() && "CLOSED".equals(d.status()) && !d.reportingAt().isAfter(clock.instant())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_IN_PAST",
					"The closing date has passed. Edit the job and choose a later one.");
		}
		if (!"CLOSED".equals(d.status()) || "CUTOFF".equals(d.closeReason())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_NOT_REOPENABLE", "This drive can't be reopened.");
		}
		if (!d.reportingAt().isAfter(clock.instant())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_IN_PAST", "This drive has already taken place.");
		}
		if (d.slotsLeft() == 0) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_FULL", "Raise the cap first: the drive is full.");
		}
		changeStatus(new Actor(recruiterId, "RECRUITER"), driveId, "OPEN", null, "DRIVE_REOPENED");
		return store.view(driveId).orElseThrow();
	}

	@Transactional
	public void deleteDraft(UUID recruiterId, UUID driveId) {
		DriveStore.DriveRow d = owned(recruiterId, driveId, true);
		if (!"DRAFT".equals(d.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_NOT_DRAFT", "Only a draft can be deleted. Close it instead.");
		}
		store.delete(driveId);
		audit.record(new Actor(recruiterId, "RECRUITER"), "DRIVE_DELETED", "DRIVE", driveId,
				Map.of("title", d.title()), null);
	}

	/** Status change with audit and an event; the caller holds the drive lock. */
	public void changeStatus(Actor actor, UUID driveId, String status, String reason, String action) {
		DriveStore.DriveRow before = store.find(driveId).orElseThrow();
		store.setStatus(driveId, status, reason, clock.instant());
		Map<String, Object> b = new LinkedHashMap<>();
		b.put("status", before.status());
		b.put("closeReason", before.closeReason());
		Map<String, Object> a = new LinkedHashMap<>();
		a.put("status", status);
		a.put("closeReason", reason);
		audit.record(actor, action, "DRIVE", driveId, b, a);
		events.publishEvent(new DriveStateChanged(driveId, status, reason));
	}

	/** Closes open drives at their reporting time (D-07). */
	@Scheduled(fixedDelayString = "${jobdrive.drives.cutoff-check:60s}")
	@Transactional
	public void closeAtCutoff() {
		for (UUID id : store.openPastCutoff(clock.instant())) {
			store.lock(id).filter(DriveStore.DriveRow::isOpen).ifPresent(d -> {
				changeStatus(Actor.SYSTEM, id, "CLOSED", "CUTOFF", "DRIVE_CLOSED");
				log.info("Drive {} closed at its reporting time", id);
			});
		}
	}

	// --- validation ---

	static DriveInput.RoleInput normalise(DriveInput.RoleInput r) {
		return new DriveInput.RoleInput(tidy(r.name()), r.description() == null ? "" : r.description().strip(),
				r.openings(), r.minExperienceMonths() == null ? 0 : r.minExperienceMonths(), r.minPct(),
				distinctSorted(r.degrees()), distinctSorted(r.branches()),
				DriveStore.list(r.batchYears()).stream().distinct().sorted().toList(),
				distinctSorted(r.requiredSkills()), distinctSorted(r.preferredSkills()));
	}

	private DriveInput normalise(DriveInput in) {
		List<DriveInput.RoleInput> roles = DriveStore.list(in.roles()).stream()
			.map(DriveService::normalise)
			.toList();
		List<DriveInput.FaqInput> faqs = DriveStore.list(in.faqs()).stream()
			.map(f -> new DriveInput.FaqInput(f.question().strip(), f.answer().strip()))
			.toList();
		// Interviews run for eight hours by default, but never past midnight.
		java.time.LocalTime end = in.endTime() != null ? in.endTime()
				: in.startTime().isAfter(java.time.LocalTime.of(15, 59)) ? java.time.LocalTime.of(23, 59)
						: in.startTime().plusHours(8);
		return new DriveInput(tidy(in.title()), in.description().strip(), tidy(in.venueName()), in.venueAddress().strip(),
				in.venueCity(), in.date(), in.startTime(), in.reportingTime(), end, in.enrollmentCap(),
				in.approvalMode() == null ? DriveInput.ApprovalMode.AUTO : in.approvalMode(),
				in.slotSize() == null ? DEFAULT_SLOT_SIZE : in.slotSize(), roles, faqs, text(in.whatToBring()),
				text(in.selectionProcess()), text(in.contactNote()), blankToNull(in.mapUrl()));
	}

	private static String text(String s) {
		return s == null ? "" : s.strip();
	}

	private static String blankToNull(String s) {
		return s == null || s.isBlank() ? null : s.strip();
	}

	private static String tidy(String s) {
		return s == null ? null : s.strip().replaceAll(" {2,}", " ");
	}

	private static List<String> distinctSorted(List<String> l) {
		return DriveStore.list(l).stream().map(String::strip).distinct().sorted().toList();
	}

	/** Returns [startsAt, reportingAt, endsAt]. */
	private Instant[] validate(DriveInput in, DriveStore.DriveRow existing) {
		Map<String, String> errors = new LinkedHashMap<>();
		if (!refs.isActive(Kind.CITY, in.venueCity())) {
			errors.put("venueCity", "Choose a city from the list");
		}
		ZoneId zone = ZoneId.of(ZONE);
		Instant starts = in.date().atTime(in.startTime()).atZone(zone).toInstant();
		Instant reporting = in.date().atTime(in.reportingTime()).atZone(zone).toInstant();
		Instant ends = in.date().atTime(in.endTime()).atZone(zone).toInstant();
		if (reporting.isAfter(starts)) {
			errors.put("reportingTime", "Reporting time must be at or before the start time");
		}
		if (in.mapUrl() != null && !in.mapUrl().matches("(?i)^https?://\\S+$")) {
			errors.put("mapUrl", "Paste a map link that starts with https://");
		}
		if (!ends.isAfter(starts)) {
			errors.put("endTime", "The end time must be after the start time");
		}
		else {
			long minutes = java.time.Duration.between(starts, ends).toMinutes();
			int slots = slotCount(in.enrollmentCap(), in.slotSize());
			if (minutes / slots < MIN_SLOT_MINUTES) {
				errors.put("slotSize", "That makes " + slots + " slots shorter than " + MIN_SLOT_MINUTES
						+ " minutes. Put more people in each slot or end the day later");
			}
		}
		boolean timeChanged = existing == null || !existing.reportingAt().equals(reporting);
		if (timeChanged && !reporting.isAfter(clock.instant())) {
			errors.put("date", "Choose a date and time in the future");
		}
		if (in.date().isAfter(clock.instant().atZone(zone).toLocalDate().plusYears(1))) {
			errors.put("date", "Drives can be planned up to a year ahead");
		}
		Set<String> names = new HashSet<>();
		for (int i = 0; i < in.roles().size(); i++) {
			DriveInput.RoleInput r = in.roles().get(i);
			String p = "roles[" + i + "].";
			if (!names.add(r.name().toLowerCase())) {
				errors.put(p + "name", "Two roles have the same name");
			}
			checkRole(errors, p, r);
		}
		int openings = in.roles().stream().mapToInt(DriveInput.RoleInput::openings).sum();
		if (in.enrollmentCap() < openings) {
			errors.put("enrollmentCap", "The cap should be at least the total openings (" + openings + ")");
		}
		if (!errors.isEmpty()) {
			throw new FieldErrorsException(errors);
		}
		return new Instant[] { starts, reporting, ends };
	}

	/** Checks one role's rules and skills, adding errors under {@code p} + field name. */
	void checkRole(Map<String, String> errors, String p, DriveInput.RoleInput r) {
		if (r.degrees().stream().anyMatch(c -> !refs.isActive(Kind.DEGREE, c))) {
			errors.put(p + "degrees", "Choose degrees from the list");
		}
		if (r.branches().stream().anyMatch(c -> !refs.isActive(Kind.BRANCH, c))) {
			errors.put(p + "branches", "Choose branches from the list");
		}
		if (r.batchYears().stream().anyMatch(y -> y < 1990 || y > 2040)) {
			errors.put(p + "batchYears", "Choose passing years between 1990 and 2040");
		}
		if (r.minPct() != null && r.minPct().scale() > 2) {
			errors.put(p + "minPct", "Use at most 2 decimal places");
		}
		if (r.requiredSkills().isEmpty()) {
			errors.put(p + "requiredSkills", "Add at least one required skill");
		}
		if (r.requiredSkills().stream().anyMatch(c -> !taxonomy.contains(c))
				|| r.preferredSkills().stream().anyMatch(c -> !taxonomy.contains(c))) {
			errors.put(p + "requiredSkills", "Choose skills from the list");
		}
		if (r.preferredSkills().stream().anyMatch(r.requiredSkills()::contains)) {
			errors.put(p + "preferredSkills", "A skill can't be both required and preferred");
		}
	}

	/** How many interview slots a drive gets: enough for its whole cap. */
	public static int slotCount(int cap, int slotSize) {
		return (cap + slotSize - 1) / slotSize;
	}

	private static boolean sameRoles(DriveView current, DriveInput in) {
		if (current.roles().size() != in.roles().size()) {
			return false;
		}
		for (int i = 0; i < in.roles().size(); i++) {
			DriveView.RoleView c = current.roles().get(i);
			DriveInput.RoleInput r = in.roles().get(i);
			if (!c.name().equals(r.name()) || c.openings() != r.openings() || !sameRequirements(c, r)) {
				return false;
			}
		}
		return true;
	}

	/** The same eligibility rules and skills, whatever the name and number of openings. */
	static boolean sameRequirements(DriveView.RoleView c, DriveInput.RoleInput r) {
		return c.minExperienceMonths() == r.minExperienceMonths() && cmp(c.minPct(), r.minPct())
				&& codes(c.degrees()).equals(r.degrees()) && codes(c.branches()).equals(r.branches())
				&& c.batchYears().equals(r.batchYears()) && codes(c.requiredSkills()).equals(r.requiredSkills())
				&& codes(c.preferredSkills()).equals(r.preferredSkills());
	}

	private static boolean cmp(java.math.BigDecimal a, java.math.BigDecimal b) {
		return a == null ? b == null : b != null && a.compareTo(b) == 0;
	}

	private static List<String> codes(List<DriveView.Named> l) {
		return l.stream().map(DriveView.Named::code).sorted().toList();
	}

	private static Map<String, Object> summary(DriveInput in) {
		Map<String, Object> m = new LinkedHashMap<>();
		m.put("title", in.title());
		m.put("date", String.valueOf(in.date()));
		m.put("startTime", String.valueOf(in.startTime()));
		m.put("endTime", String.valueOf(in.endTime()));
		m.put("slotSize", in.slotSize());
		m.put("venueCity", in.venueCity());
		m.put("enrollmentCap", in.enrollmentCap());
		m.put("approvalMode", in.approvalMode().name());
		m.put("roles", in.roles().stream().map(DriveInput.RoleInput::name).toList());
		return m;
	}

	private static Map<String, Object> summary(DriveView v) {
		Map<String, Object> m = new LinkedHashMap<>();
		m.put("title", v.title());
		m.put("date", String.valueOf(v.date()));
		m.put("startTime", String.valueOf(v.startTime()));
		m.put("endTime", String.valueOf(v.endTime()));
		m.put("slotSize", v.slotSize());
		m.put("venueCity", v.venueCity());
		m.put("enrollmentCap", v.enrollmentCap());
		m.put("approvalMode", v.approvalMode());
		m.put("roles", v.roles().stream().map(DriveView.RoleView::name).toList());
		return m;
	}

}
