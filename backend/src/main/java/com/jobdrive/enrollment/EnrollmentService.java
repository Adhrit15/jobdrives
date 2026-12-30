package com.jobdrive.enrollment;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.cv.CvService;
import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore;
import com.jobdrive.drive.DriveStore.DriveRow;
import com.jobdrive.drive.DriveView;
import com.jobdrive.match.Eligibility;
import com.jobdrive.match.MatchScorer;
import com.jobdrive.match.SeekerFacts;
import com.jobdrive.match.SeekerFactsService;
import com.jobdrive.notify.NotificationService;
import com.jobdrive.slot.SlotService;

/**
 * The enrollment lifecycle. Every change that affects a drive's counts first locks the drive
 * row ({@code select ... for update}), so concurrent enrollments are serialised per drive and the
 * cap can never be exceeded (acceptance criterion 3).
 *
 * <pre>
 *   enroll ──AUTO──▶ CONFIRMED ──withdraw / no reconfirm──▶ WITHDRAWN
 *          ──MANUAL─▶ PENDING ──approve──▶ CONFIRMED
 *                            └─reject───▶ REJECTED
 *   drive full ──▶ WAITLISTED ──slot frees──▶ CONFIRMED or PENDING
 * </pre>
 *
 * PENDING and CONFIRMED count toward the cap; WAITLISTED doesn't.
 *
 * <p>Applying to a job opening (D-84) is the same thing without a seat: it starts PENDING, the
 * recruiter may move it forward (CONFIRMED) or turn it down (REJECTED, from either state), and there
 * is no slot, waitlist or reconfirmation.
 */
@Service
public class EnrollmentService {

	private static final Logger log = LoggerFactory.getLogger(EnrollmentService.class);

	static final List<String> ACTIVE = List.of("PENDING", "CONFIRMED");

	/** Published inside the transaction; the live view sends it after commit. */
	public record EnrollmentChanged(UUID driveId, UUID enrollmentId) {
	}

	record Row(UUID id, UUID driveId, UUID roleId, UUID seekerId, String status, Instant enrolledAt,
			Instant reconfirmRequestedAt, Instant reconfirmedAt) {
	}

	private final JdbcClient jdbc;
	private final DriveStore drives;
	private final DriveService driveService;
	private final SeekerFactsService facts;
	private final CvService cvs;
	private final AuditService audit;
	private final NotificationService notifications;
	private final SlotService slots;
	private final ApplicationEventPublisher events;
	private final Clock clock;
	private final Duration reconfirmBefore;
	private final Duration reconfirmDeadlineBefore;

	EnrollmentService(JdbcClient jdbc, DriveStore drives, DriveService driveService, SeekerFactsService facts,
			CvService cvs, AuditService audit, NotificationService notifications, SlotService slots,
			ApplicationEventPublisher events,
			Clock clock, @Value("${jobdrive.enrollment.reconfirm-before:24h}") Duration reconfirmBefore,
			@Value("${jobdrive.enrollment.reconfirm-deadline-before:12h}") Duration reconfirmDeadlineBefore) {
		this.jdbc = jdbc;
		this.drives = drives;
		this.driveService = driveService;
		this.facts = facts;
		this.cvs = cvs;
		this.audit = audit;
		this.notifications = notifications;
		this.slots = slots;
		this.events = events;
		this.clock = clock;
		this.reconfirmBefore = reconfirmBefore;
		this.reconfirmDeadlineBefore = reconfirmDeadlineBefore;
	}

	static ApiException notFound() {
		return new ApiException(HttpStatus.NOT_FOUND, "ENROLLMENT_NOT_FOUND", "That enrollment doesn't exist.");
	}

	/** Thrown with the reasons so the app can show them (acceptance criterion 5). */
	public static class NotEligibleException extends ApiException {

		private final List<String> reasons;

		NotEligibleException(List<String> reasons) {
			super(HttpStatus.UNPROCESSABLE_CONTENT, "NOT_ELIGIBLE", reasons.getFirst());
			this.reasons = reasons;
		}

		public List<String> getReasons() {
			return reasons;
		}

	}

	// ---------------------------------------------------------------- seeker actions

	/** Enrolls the seeker in one role of an open drive. */
	@Transactional
	public UUID enroll(UUID seekerId, UUID driveId, UUID roleId) {
		Prepared p = prepare(seekerId, driveId, roleId);
		DriveRow d = drives.lock(driveId).orElseThrow(DriveService::notFound);
		if (d.isJob()) {
			return apply(seekerId, d, roleId, p);
		}
		ensureNoActive(seekerId, driveId);
		if (!d.isOpen() || d.slotsLeft() == 0) {
			if (isFull(d)) {
				throw new ApiException(HttpStatus.CONFLICT, "DRIVE_FULL",
						"All slots are taken. You can join the waitlist instead.");
			}
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_CLOSED", "Enrollment for this drive is closed.");
		}
		String status = "MANUAL".equals(d.approvalMode()) ? "PENDING" : "CONFIRMED";
		UUID id = insert(driveId, roleId, seekerId, status, p.score(), d);
		drives.addToActiveCount(driveId, 1);
		String slot = slotSentence(slots.assign(d, id));
		Actor seeker = new Actor(seekerId, "SEEKER");
		audit.record(seeker, "ENROLLED", "ENROLLMENT", id, null,
				Map.of("driveId", driveId, "roleId", roleId, "status", status));
		cvs.extendRetention(seekerId);
		if ("CONFIRMED".equals(status)) {
			notifications.notify(seekerId, "ENROLLMENT_CONFIRMED", "You're enrolled",
					"Your place at " + d.title() + " is confirmed." + slot, driveId, id);
		}
		else {
			notifications.notify(seekerId, "ENROLLMENT_PENDING", "Enrollment received",
					"The recruiter will review your enrollment for " + d.title() + "." + slot, driveId, id);
		}
		if (d.activeCount() + 1 >= d.enrollmentCap()) {
			driveService.changeStatus(Actor.SYSTEM, driveId, "CLOSED", "CAP_REACHED", "DRIVE_CLOSED");
			notifyDriveClosed(driveId, d.title());
		}
		events.publishEvent(new EnrollmentChanged(driveId, id));
		return id;
	}

	/** Applies to a job opening. The caller holds the lock. One application per person: a declined one is final. */
	private UUID apply(UUID seekerId, DriveRow d, UUID roleId, Prepared p) {
		boolean applied = jdbc.sql("""
				select exists(select 1 from enrollments where drive_id = :d and seeker_id = :s and status <> 'WITHDRAWN')
				""").param("d", d.id()).param("s", seekerId).query(Boolean.class).single();
		if (applied) {
			throw new ApiException(HttpStatus.CONFLICT, "ALREADY_ENROLLED", "You've already applied for this job.");
		}
		if (!d.isOpen() || d.slotsLeft() == 0 || !d.reportingAt().isAfter(clock.instant())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_CLOSED", "This job is no longer taking applications.");
		}
		UUID id = insert(d.id(), roleId, seekerId, "PENDING", p.score(), d);
		drives.addToActiveCount(d.id(), 1);
		audit.record(new Actor(seekerId, "SEEKER"), "APPLIED", "ENROLLMENT", id, null, Map.of("jobId", d.id()));
		cvs.extendRetention(seekerId);
		notifications.notify(seekerId, "APPLICATION_SENT", "Application sent",
				"Your application for " + d.title() + " is with the recruiter. You can message them from the job.", d.id(),
				id);
		// Applications arrive over weeks, so whoever posted the job is told about each one.
		jdbc.sql("""
				select d.created_by, coalesce(p.full_name, 'A candidate') as name from drives d
				join recruiter_profiles r on r.user_id = d.created_by and r.company_id = d.company_id and r.status = 'ACTIVE'
				left join seeker_profiles p on p.user_id = :s where d.id = :d
				""")
			.param("s", seekerId)
			.param("d", d.id())
			.query((rs, n) -> Map.entry(rs.getObject(1, UUID.class), rs.getString(2)))
			.list()
			.forEach(r -> notifications.notify(r.getKey(), "NEW_APPLICATION", "New application",
					r.getValue() + " applied for " + d.title() + ".", d.id(), id));
		events.publishEvent(new EnrollmentChanged(d.id(), id));
		return id;
	}

	/** Joins the waitlist of a full drive (Phase 2). */
	@Transactional
	public UUID joinWaitlist(UUID seekerId, UUID driveId, UUID roleId) {
		Prepared p = prepare(seekerId, driveId, roleId);
		DriveRow d = drives.lock(driveId).orElseThrow(DriveService::notFound);
		if (d.isJob()) {
			throw new ApiException(HttpStatus.CONFLICT, "NO_WAITLIST", "Jobs don't have a waitlist.");
		}
		ensureNoActive(seekerId, driveId);
		if (!isFull(d)) {
			throw new ApiException(HttpStatus.CONFLICT, d.isOpen() ? "SLOTS_AVAILABLE" : "DRIVE_CLOSED",
					d.isOpen() ? "There are free slots: enroll directly." : "Enrollment for this drive is closed.");
		}
		UUID id = insert(driveId, roleId, seekerId, "WAITLISTED", p.score(), d);
		audit.record(new Actor(seekerId, "SEEKER"), "WAITLISTED", "ENROLLMENT", id, null,
				Map.of("driveId", driveId, "roleId", roleId));
		cvs.extendRetention(seekerId);
		notifications.notify(seekerId, "WAITLISTED", "You're on the waitlist",
				"We'll confirm your place at " + d.title() + " automatically if a slot frees up.", driveId, id);
		events.publishEvent(new EnrollmentChanged(driveId, id));
		return id;
	}

	@Transactional
	public void withdraw(UUID seekerId, UUID enrollmentId) {
		Row e = mine(seekerId, enrollmentId);
		DriveRow d = drives.lock(e.driveId()).orElseThrow();
		e = row(enrollmentId).orElseThrow();
		if (!List.of("PENDING", "CONFIRMED", "WAITLISTED").contains(e.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "NOT_ACTIVE", "This enrollment is no longer active.");
		}
		if (!d.isJob() && !d.reportingAt().isAfter(clock.instant())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_STARTED", "The drive has already started.");
		}
		release(d, e, "SEEKER", new Actor(seekerId, "SEEKER"));
	}

	@Transactional
	public void reconfirm(UUID seekerId, UUID enrollmentId) {
		Row e = mine(seekerId, enrollmentId);
		drives.lock(e.driveId());
		e = row(enrollmentId).orElseThrow();
		if (!"CONFIRMED".equals(e.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "NOT_CONFIRMED", "Only a confirmed place can be reconfirmed.");
		}
		if (e.reconfirmedAt() == null) {
			jdbc.sql("update enrollments set reconfirmed_at = :now, updated_at = :now where id = :id")
				.param("now", Timestamp.from(clock.instant()))
				.param("id", enrollmentId)
				.update();
			audit.record(new Actor(seekerId, "SEEKER"), "RECONFIRMED", "ENROLLMENT", enrollmentId, null, null);
			events.publishEvent(new EnrollmentChanged(e.driveId(), enrollmentId));
		}
	}

	// ---------------------------------------------------------------- recruiter actions

	@Transactional
	public void approve(UUID recruiterId, UUID enrollmentId) {
		Row e = forRecruiter(recruiterId, enrollmentId);
		DriveRow d = drives.lock(e.driveId()).orElseThrow();
		e = row(enrollmentId).orElseThrow();
		if (!"PENDING".equals(e.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "NOT_PENDING", "Only a pending enrollment can be approved.");
		}
		setStatus(e, "CONFIRMED", recruiterId, null);
		if (!d.isJob() && clock.instant().isAfter(d.reportingAt().minus(reconfirmBefore))) {
			markReconfirmed(e.id());
		}
		audit.record(new Actor(recruiterId, "RECRUITER"), "ENROLLMENT_APPROVED", "ENROLLMENT", e.id(),
				Map.of("status", "PENDING"), Map.of("status", "CONFIRMED"));
		if (d.isJob()) {
			notifications.notify(e.seekerId(), "APPLICATION_FORWARD", "Your application is moving forward",
					"The recruiter wants to take your application for " + d.title()
							+ " further. They will contact you; watch your messages.",
					d.id(), e.id());
		}
		else {
			notifications.notify(e.seekerId(), "ENROLLMENT_APPROVED", "You're approved",
					"Your place at " + d.title() + " is confirmed." + slotSentence(slots.slotOf(e.id()).orElse(null)),
					d.id(), e.id());
		}
		events.publishEvent(new EnrollmentChanged(d.id(), e.id()));
	}

	@Transactional
	public void reject(UUID recruiterId, UUID enrollmentId) {
		Row e = forRecruiter(recruiterId, enrollmentId);
		DriveRow d = drives.lock(e.driveId()).orElseThrow();
		e = row(enrollmentId).orElseThrow();
		if (!"PENDING".equals(e.status()) && !(d.isJob() && "CONFIRMED".equals(e.status()))) {
			throw new ApiException(HttpStatus.CONFLICT, "NOT_PENDING", "Only a pending enrollment can be rejected.");
		}
		setStatus(e, "REJECTED", recruiterId, null);
		slots.release(e.id());
		drives.addToActiveCount(d.id(), -1);
		audit.record(new Actor(recruiterId, "RECRUITER"), "ENROLLMENT_REJECTED", "ENROLLMENT", e.id(),
				Map.of("status", e.status()), Map.of("status", "REJECTED"));
		notifications.notify(e.seekerId(), d.isJob() ? "APPLICATION_DECLINED" : "ENROLLMENT_REJECTED",
				d.isJob() ? "Application update" : "Enrollment not accepted",
				d.isJob() ? "The recruiter isn't taking your application for " + d.title() + " further this time."
						: "The recruiter didn't accept your enrollment for " + d.title() + ".",
				d.id(), e.id());
		events.publishEvent(new EnrollmentChanged(d.id(), e.id()));
		refill(d.id());
	}

	public record Override(Integer scoreOverride, String reason, Boolean shortlisted, boolean clearOverride) {
	}

	/** Score override and shortlist, both audited (Phase 2). */
	@Transactional
	public void override(UUID recruiterId, UUID enrollmentId, Override o) {
		Row e = forRecruiter(recruiterId, enrollmentId);
		drives.lock(e.driveId());
		Map<String, Object> before = jdbc.sql("""
				select score_override, override_reason, shortlisted from enrollments where id = :id
				""")
			.param("id", enrollmentId)
			.query((rs, n) -> {
				Map<String, Object> m = new LinkedHashMap<>();
				m.put("scoreOverride", rs.getObject(1));
				m.put("reason", rs.getString(2));
				m.put("shortlisted", rs.getBoolean(3));
				return m;
			})
			.single();
		Map<String, Object> after = new LinkedHashMap<>(before);
		if (o.clearOverride()) {
			after.put("scoreOverride", null);
			after.put("reason", null);
		}
		else if (o.scoreOverride() != null) {
			if (o.reason() == null || o.reason().isBlank()) {
				throw new com.jobdrive.common.FieldErrorsException(Map.of("reason", "Say why you changed the score"));
			}
			after.put("scoreOverride", o.scoreOverride());
			after.put("reason", o.reason().strip());
		}
		if (o.shortlisted() != null) {
			after.put("shortlisted", o.shortlisted());
		}
		jdbc.sql("""
				update enrollments set score_override = :score, override_reason = :reason, shortlisted = :short,
				       updated_at = :now where id = :id
				""")
			.param("score", after.get("scoreOverride"))
			.param("reason", after.get("reason"))
			.param("short", after.get("shortlisted"))
			.param("now", Timestamp.from(clock.instant()))
			.param("id", enrollmentId)
			.update();
		audit.record(new Actor(recruiterId, "RECRUITER"), "ENROLLMENT_OVERRIDDEN", "ENROLLMENT", enrollmentId, before,
				after);
		events.publishEvent(new EnrollmentChanged(e.driveId(), enrollmentId));
	}

	// ---------------------------------------------------------------- scheduled and account jobs

	/**
	 * Reconfirmation (Phase 2): 24 hours before reporting, confirmed seekers are asked to
	 * reconfirm; 12 hours before, places nobody reconfirmed are released to the waitlist.
	 */
	@Scheduled(fixedDelayString = "${jobdrive.enrollment.reconfirm-check:5m}", initialDelayString = "30s")
	@Transactional
	public void runReconfirmation() {
		Instant now = clock.instant();
		List<UUID> toAsk = jdbc.sql("""
				select id from drives where kind = 'DRIVE' and status in ('OPEN', 'CLOSED') and coalesce(close_reason, '') <> 'CUTOFF'
				  and reconfirm_requested_at is null and reporting_at > :now and reporting_at - cast(:before as interval) <= :now
				""")
			.param("now", Timestamp.from(now))
			.param("before", reconfirmBefore.toSeconds() + " seconds")
			.query(UUID.class)
			.list();
		for (UUID driveId : toAsk) {
			requestReconfirmation(driveId);
		}
		List<UUID> toRelease = jdbc.sql("""
				select id from drives where reconfirm_requested_at is not null and reporting_at > :now
				  and reporting_at - cast(:before as interval) <= :now
				  and exists (select 1 from enrollments e where e.drive_id = drives.id and e.status = 'CONFIRMED'
				              and e.reconfirm_requested_at is not null and e.reconfirmed_at is null)
				""")
			.param("now", Timestamp.from(now))
			.param("before", reconfirmDeadlineBefore.toSeconds() + " seconds")
			.query(UUID.class)
			.list();
		for (UUID driveId : toRelease) {
			releaseUnconfirmed(driveId);
		}
	}

	@Transactional
	public void requestReconfirmation(UUID driveId) {
		DriveRow d = drives.lock(driveId).orElseThrow();
		Instant now = clock.instant();
		jdbc.sql("update drives set reconfirm_requested_at = :now where id = :id").param("now", Timestamp.from(now))
			.param("id", driveId)
			.update();
		List<Row> confirmed = rows("drive_id = :d and status = 'CONFIRMED' and reconfirmed_at is null", Map.of("d", driveId));
		for (Row e : confirmed) {
			jdbc.sql("update enrollments set reconfirm_requested_at = :now, updated_at = :now where id = :id")
				.param("now", Timestamp.from(now))
				.param("id", e.id())
				.update();
			notifications.notify(e.seekerId(), "RECONFIRM_REQUEST", "Are you still coming?",
					"Please reconfirm your place at " + d.title() + " in the app, or it will be offered to the waitlist.",
					driveId, e.id());
		}
		audit.record(Actor.SYSTEM, "RECONFIRMATION_REQUESTED", "DRIVE", driveId, null,
				Map.of("enrollments", confirmed.size()));
		log.info("Reconfirmation requested for {} enrollments of drive {}", confirmed.size(), driveId);
	}

	@Transactional
	public void releaseUnconfirmed(UUID driveId) {
		DriveRow d = drives.lock(driveId).orElseThrow();
		List<Row> stale = rows(
				"drive_id = :d and status = 'CONFIRMED' and reconfirm_requested_at is not null and reconfirmed_at is null",
				Map.of("d", driveId));
		for (Row e : stale) {
			d = drives.find(driveId).orElseThrow();
			release(d, e, "NO_RECONFIRM", Actor.SYSTEM);
		}
	}

	/** "Delete my account" (D-22): active enrollments are withdrawn, every enrollment anonymised. */
	@Transactional
	public void eraseFor(UUID seekerId) {
		for (Row e : rows("seeker_id = :s and status in ('PENDING', 'CONFIRMED', 'WAITLISTED')", Map.of("s", seekerId))) {
			DriveRow d = drives.lock(e.driveId()).orElseThrow();
			release(d, row(e.id()).orElseThrow(), "ACCOUNT_DELETED", new Actor(seekerId, "SEEKER"));
		}
		jdbc.sql("update enrollment_messages set sender_id = null where sender_id = :s").param("s", seekerId).update();
		jdbc.sql("update enrollments set seeker_id = null where seeker_id = :s").param("s", seekerId).update();
	}

	// ---------------------------------------------------------------- internals

	private record Prepared(SeekerFacts facts, Integer score) {
	}

	/** Checks that don't need the lock: profile, CV, the role, eligibility. */
	private Prepared prepare(UUID seekerId, UUID driveId, UUID roleId) {
		SeekerFacts f = facts.load(seekerId).orElseThrow(SeekerFactsService::profileRequired);
		if (!f.hasCv()) {
			throw new ApiException(HttpStatus.CONFLICT, "CV_REQUIRED", "Upload your CV first.");
		}
		DriveView v = drives.view(driveId).filter(x -> !"DRAFT".equals(x.status())).orElseThrow(DriveService::notFound);
		if (!drives.companyRecruiting(driveId)) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_CLOSED", "This company isn't recruiting on JobDrives now.");
		}
		DriveView.RoleView role = v.role(roleId);
		if (role == null) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "ROLE_NOT_FOUND", v.isJob() ? "This job has changed. Reload the page." : "Choose a role from this drive.");
		}
		List<String> reasons = Eligibility.reasons(role, f);
		if (!reasons.isEmpty()) {
			throw new NotEligibleException(reasons);
		}
		return new Prepared(f, MatchScorer.score(role, v.description(), f).score());
	}

	private static boolean isFull(DriveRow d) {
		return d.slotsLeft() == 0 && (d.isOpen() || "CAP_REACHED".equals(d.closeReason()));
	}

	private void ensureNoActive(UUID seekerId, UUID driveId) {
		Boolean exists = jdbc.sql("""
				select exists(select 1 from enrollments where drive_id = :d and seeker_id = :s
				              and status in ('PENDING', 'CONFIRMED', 'WAITLISTED'))
				""")
			.param("d", driveId)
			.param("s", seekerId)
			.query(Boolean.class)
			.single();
		if (exists) {
			throw new ApiException(HttpStatus.CONFLICT, "ALREADY_ENROLLED", "You're already enrolled in this drive.");
		}
	}

	private UUID insert(UUID driveId, UUID roleId, UUID seekerId, String status, Integer score, DriveRow d) {
		UUID id = UUID.randomUUID();
		Instant now = clock.instant();
		// Enrolling after the reconfirmation request is itself a reconfirmation.
		boolean late = "CONFIRMED".equals(status) && now.isAfter(d.reportingAt().minus(reconfirmBefore));
		try {
			jdbc.sql("""
					insert into enrollments (id, drive_id, role_id, seeker_id, status, match_score, enrolled_at, updated_at,
					                         reconfirm_requested_at, reconfirmed_at, token_no)
					values (:id, :d, :r, :s, :status, :score, :now, :now, :late, :late,
					        (select coalesce(max(token_no), 0) + 1 from enrollments where drive_id = :d))
					""")
				.param("id", id)
				.param("d", driveId)
				.param("r", roleId)
				.param("s", seekerId)
				.param("status", status)
				.param("score", score)
				.param("now", Timestamp.from(now))
				.param("late", late ? Timestamp.from(now) : null)
				.update();
			// The company keeps a copy of the CV in its Google Drive, if it connected one (D-76).
			jdbc.sql("""
					insert into cv_exports (id, company_id, enrollment_id, created_at, next_try_at)
					select :x, d.company_id, :id, :now, :now from drives d join companies c on c.id = d.company_id
					where d.id = :d and c.drive_folder_id is not null
					  and exists (select 1 from cv_documents cv where cv.seeker_id = :s)
					""")
				.param("x", UUID.randomUUID())
				.param("id", id)
				.param("d", driveId)
				.param("s", seekerId)
				.param("now", Timestamp.from(now))
				.update();
		}
		catch (DuplicateKeyException e) {
			throw new ApiException(HttpStatus.CONFLICT, "ALREADY_ENROLLED", "You're already enrolled in this drive.");
		}
		return id;
	}

	/** Frees the seeker's place (or waitlist spot) and refills from the waitlist. Caller holds the lock. */
	private void release(DriveRow d, Row e, String reason, Actor actor) {
		boolean counted = ACTIVE.contains(e.status());
		jdbc.sql("""
				update enrollments set status = 'WITHDRAWN', withdrawn_at = :now, withdraw_reason = :reason, updated_at = :now
				where id = :id
				""")
			.param("now", Timestamp.from(clock.instant()))
			.param("reason", reason)
			.param("id", e.id())
			.update();
		if (counted) {
			slots.release(e.id());
			drives.addToActiveCount(d.id(), -1);
		}
		audit.record(actor, "ENROLLMENT_WITHDRAWN", "ENROLLMENT", e.id(), Map.of("status", e.status()),
				Map.of("status", "WITHDRAWN", "reason", reason));
		if ("NO_RECONFIRM".equals(reason)) {
			notifications.notify(e.seekerId(), "PLACE_RELEASED", "Your place was released",
					"You didn't reconfirm in time, so your place at " + d.title() + " went to the waitlist.", d.id(), e.id());
		}
		events.publishEvent(new EnrollmentChanged(d.id(), e.id()));
		if (counted) {
			refill(d.id());
		}
	}

	/**
	 * After a slot frees: promote the oldest waitlisted seekers while slots remain, then make
	 * the drive's status match its count (reopen if it had closed at cap, close if full again).
	 */
	private void refill(UUID driveId) {
		DriveRow d = drives.find(driveId).orElseThrow();
		boolean beforeCutoff = d.reportingAt().isAfter(clock.instant());
		boolean capClosed = "CLOSED".equals(d.status()) && "CAP_REACHED".equals(d.closeReason());
		if (beforeCutoff && (d.isOpen() || capClosed)) {
			List<Row> waiting = rows("drive_id = :d and status = 'WAITLISTED' order by enrolled_at limit :n",
					Map.of("d", driveId, "n", d.slotsLeft()));
			for (Row w : waiting) {
				String status = "MANUAL".equals(d.approvalMode()) ? "PENDING" : "CONFIRMED";
				setStatus(w, status, null, null);
				if ("CONFIRMED".equals(status) && clock.instant().isAfter(d.reportingAt().minus(reconfirmBefore))) {
					markReconfirmed(w.id());
				}
				drives.addToActiveCount(driveId, 1);
				String slot = slotSentence(slots.assign(d, w.id()));
				audit.record(Actor.SYSTEM, "WAITLIST_PROMOTED", "ENROLLMENT", w.id(), Map.of("status", "WAITLISTED"),
						Map.of("status", status));
				notifications.notify(w.seekerId(), "WAITLIST_PROMOTED", "A place opened up for you",
						("CONFIRMED".equals(status) ? "Your place at " + d.title() + " is now confirmed."
								: "You moved off the waitlist for " + d.title() + ". The recruiter will review your enrollment.")
								+ slot,
						driveId, w.id());
				events.publishEvent(new EnrollmentChanged(driveId, w.id()));
			}
			d = drives.find(driveId).orElseThrow();
			if (capClosed && d.slotsLeft() > 0) {
				driveService.changeStatus(Actor.SYSTEM, driveId, "OPEN", null, "DRIVE_REOPENED");
			}
			else if (d.isOpen() && d.slotsLeft() == 0) {
				driveService.changeStatus(Actor.SYSTEM, driveId, "CLOSED", "CAP_REACHED", "DRIVE_CLOSED");
			}
		}
	}

	private static String slotSentence(com.jobdrive.drive.InterviewSlot s) {
		return s == null ? "" : " Your interview slot is " + SlotService.describe(s) + ".";
	}

	private void markReconfirmed(UUID id) {
		jdbc.sql("""
				update enrollments set reconfirm_requested_at = coalesce(reconfirm_requested_at, :now),
				       reconfirmed_at = :now where id = :id
				""")
			.param("now", Timestamp.from(clock.instant()))
			.param("id", id)
			.update();
	}

	private void setStatus(Row e, String status, UUID decidedBy, String reason) {
		jdbc.sql("""
				update enrollments set status = :status, decided_at = case when cast(:by as uuid) is null then decided_at else :now end,
				       decided_by = coalesce(cast(:by as uuid), decided_by), updated_at = :now where id = :id
				""")
			.param("status", status)
			.param("by", decidedBy)
			.param("now", Timestamp.from(clock.instant()))
			.param("id", e.id())
			.update();
	}

	private void notifyDriveClosed(UUID driveId, String title) {
		// Waitlisted seekers learn that the drive filled; enrolled ones need nothing.
		for (Row w : rows("drive_id = :d and status = 'WAITLISTED'", Map.of("d", driveId))) {
			notifications.notify(w.seekerId(), "DRIVE_FULL", "Drive is full",
					title + " is full. You stay on the waitlist.", driveId, w.id());
		}
	}

	Optional<Row> row(UUID id) {
		List<Row> l = rows("id = :id", Map.of("id", id));
		return l.isEmpty() ? Optional.empty() : Optional.of(l.getFirst());
	}

	private List<Row> rows(String where, Map<String, ?> params) {
		var spec = jdbc.sql("""
				select id, drive_id, role_id, seeker_id, status, enrolled_at, reconfirm_requested_at, reconfirmed_at
				from enrollments where
				""" + where);
		for (var p : params.entrySet()) {
			spec = spec.param(p.getKey(), p.getValue());
		}
		return spec.query((rs, n) -> new Row(rs.getObject("id", UUID.class), rs.getObject("drive_id", UUID.class),
				rs.getObject("role_id", UUID.class), rs.getObject("seeker_id", UUID.class), rs.getString("status"),
				rs.getTimestamp("enrolled_at").toInstant(), instant(rs.getTimestamp("reconfirm_requested_at")),
				instant(rs.getTimestamp("reconfirmed_at"))))
			.list();
	}

	private static Instant instant(Timestamp t) {
		return t == null ? null : t.toInstant();
	}

	Row mine(UUID seekerId, UUID enrollmentId) {
		Row e = row(enrollmentId).orElseThrow(EnrollmentService::notFound);
		if (!seekerId.equals(e.seekerId())) {
			throw notFound();
		}
		return e;
	}

	Row forRecruiter(UUID recruiterId, UUID enrollmentId) {
		Row e = row(enrollmentId).orElseThrow(EnrollmentService::notFound);
		driveService.owned(recruiterId, e.driveId(), false);
		return e;
	}

}
