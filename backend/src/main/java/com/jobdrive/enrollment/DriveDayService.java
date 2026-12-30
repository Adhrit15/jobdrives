package com.jobdrive.enrollment;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore;
import com.jobdrive.drive.DriveStore.DriveRow;
import com.jobdrive.drive.DriveView;
import com.jobdrive.notify.NotificationService;

/**
 * Drive day and results (D-73): check candidates in by token number, rate them and keep panel
 * notes, record each outcome, publish results to candidates, and export everything as CSV.
 */
@Service
public class DriveDayService {

	public static final List<String> OUTCOMES = List.of("SELECTED", "ON_HOLD", "NOT_SELECTED");

	private final JdbcClient jdbc;
	private final EnrollmentService enrollments;
	private final EnrollmentQueries queries;
	private final DriveService driveService;
	private final DriveStore drives;
	private final NotificationService notifications;
	private final AuditService audit;
	private final ApplicationEventPublisher events;
	private final Clock clock;

	DriveDayService(JdbcClient jdbc, EnrollmentService enrollments, EnrollmentQueries queries,
			DriveService driveService, DriveStore drives, NotificationService notifications, AuditService audit,
			ApplicationEventPublisher events, Clock clock) {
		this.jdbc = jdbc;
		this.enrollments = enrollments;
		this.queries = queries;
		this.driveService = driveService;
		this.drives = drives;
		this.notifications = notifications;
		this.audit = audit;
		this.events = events;
		this.clock = clock;
	}

	/** Marks a confirmed candidate as arrived (or undoes it). */
	@Transactional
	public EnrollmentQueries.Enrollee checkIn(UUID recruiterId, UUID enrollmentId, boolean arrived) {
		EnrollmentService.Row e = enrollments.forRecruiter(recruiterId, enrollmentId);
		requireDrive(drives.find(e.driveId()).orElseThrow());
		if (!"CONFIRMED".equals(e.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "NOT_CONFIRMED", "Only confirmed candidates can be checked in.");
		}
		jdbc.sql("""
				update enrollments set checked_in_at = :at, checked_in_by = :by, updated_at = :now where id = :id
				""")
			.param("at", arrived ? Timestamp.from(clock.instant()) : null)
			.param("by", arrived ? recruiterId : null)
			.param("now", Timestamp.from(clock.instant()))
			.param("id", enrollmentId)
			.update();
		audit.record(new Actor(recruiterId, "RECRUITER"), arrived ? "CHECKED_IN" : "CHECK_IN_UNDONE", "ENROLLMENT",
				enrollmentId, null, Map.of("driveId", e.driveId().toString()));
		events.publishEvent(new EnrollmentService.EnrollmentChanged(e.driveId(), enrollmentId));
		return queries.enrollee(enrollmentId).orElseThrow();
	}

	/** Finds a candidate by token number, for the check-in desk. */
	@Transactional(readOnly = true)
	public EnrollmentQueries.Enrollee byToken(UUID recruiterId, UUID driveId, int token) {
		driveService.owned(recruiterId, driveId, false);
		UUID id = jdbc.sql("select id from enrollments where drive_id = :d and token_no = :t")
			.param("d", driveId)
			.param("t", token)
			.query(UUID.class)
			.optional()
			.orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "TOKEN_NOT_FOUND", "No candidate has token " + token + "."));
		return queries.enrollee(id).orElseThrow();
	}

	public record Assessment(Integer rating, String panelNote, String outcome, String outcomeNote, boolean clearRating,
			boolean clearOutcome) {
	}

	/** Rating, panel notes and outcome. Once results are out, a changed outcome reaches the candidate at once. */
	@Transactional
	public EnrollmentQueries.Enrollee assess(UUID recruiterId, UUID enrollmentId, Assessment a) {
		EnrollmentService.Row e = enrollments.forRecruiter(recruiterId, enrollmentId);
		DriveRow d = driveService.owned(recruiterId, e.driveId(), true);
		requireDrive(d);
		Map<String, Object> before = current(enrollmentId);
		Map<String, Object> sets = new LinkedHashMap<>();
		if (a.clearRating()) {
			sets.put("rating", null);
		}
		else if (a.rating() != null) {
			if (a.rating() < 1 || a.rating() > 5) {
				throw new ApiException(HttpStatus.BAD_REQUEST, "RATING_INVALID", "Rate from 1 to 5.");
			}
			sets.put("rating", a.rating());
		}
		if (a.panelNote() != null) {
			sets.put("panel_note", clip(a.panelNote(), 1000));
		}
		if (a.clearOutcome()) {
			sets.put("outcome", null);
			sets.put("outcome_note", null);
		}
		else if (a.outcome() != null) {
			if (!OUTCOMES.contains(a.outcome())) {
				throw new ApiException(HttpStatus.BAD_REQUEST, "OUTCOME_INVALID", "Choose Selected, On hold or Not selected.");
			}
			if (!"CONFIRMED".equals(e.status())) {
				throw new ApiException(HttpStatus.CONFLICT, "NOT_CONFIRMED", "Only confirmed candidates get a result.");
			}
			sets.put("outcome", a.outcome());
			sets.put("outcome_note", a.outcomeNote() == null ? null : clip(a.outcomeNote(), 500));
		}
		else if (a.outcomeNote() != null) {
			sets.put("outcome_note", clip(a.outcomeNote(), 500));
		}
		if (sets.isEmpty()) {
			return queries.enrollee(enrollmentId).orElseThrow();
		}
		boolean outcomeTouched = sets.containsKey("outcome");
		StringBuilder sql = new StringBuilder("update enrollments set updated_at = :now");
		sets.keySet().forEach(k -> sql.append(", ").append(k).append(" = :").append(k));
		if (outcomeTouched) {
			sql.append(", outcome_at = :now, outcome_by = :by");
		}
		var spec = jdbc.sql(sql + " where id = :id").param("id", enrollmentId).param("now", Timestamp.from(clock.instant()))
			.param("by", recruiterId);
		for (var s : sets.entrySet()) {
			spec = spec.param(s.getKey(), s.getValue());
		}
		spec.update();
		Map<String, Object> after = current(enrollmentId);
		audit.record(new Actor(recruiterId, "RECRUITER"), "ASSESSED", "ENROLLMENT", enrollmentId, before, after);
		String published = jdbc.sql("select cast(results_published_at as text) from drives where id = :d")
			.param("d", d.id()).query(String.class).optional().orElse(null);
		if (published != null && outcomeTouched && after.get("outcome") != null
				&& !after.get("outcome").equals(before.get("outcome")) && e.seekerId() != null) {
			notifyResult(e.seekerId(), d, enrollmentId, (String) after.get("outcome"), (String) after.get("outcome_note"));
		}
		events.publishEvent(new EnrollmentService.EnrollmentChanged(e.driveId(), enrollmentId));
		return queries.enrollee(enrollmentId).orElseThrow();
	}

	public record RoleResult(UUID roleId, String roleName, int openings, int confirmed, int checkedIn, int selected,
			int onHold, int notSelected) {
	}

	public record Selected(int tokenNo, String name, String roleName, Integer rating, String note) {
	}

	public record Results(Instant publishedAt, int pendingDecisions, List<RoleResult> roles, List<Selected> selected) {
	}

	@Transactional(readOnly = true)
	public Results results(UUID recruiterId, UUID driveId) {
		driveService.owned(recruiterId, driveId, false);
		return resultsOf(driveId);
	}

	/** Tells every candidate with an outcome; later outcome changes are told one by one (see assess). */
	@Transactional
	public Results publish(UUID recruiterId, UUID driveId) {
		DriveRow d = driveService.owned(recruiterId, driveId, true);
		requireDrive(d);
		Instant now = clock.instant();
		jdbc.sql("update drives set results_published_at = :now, updated_at = :now where id = :d")
			.param("now", Timestamp.from(now)).param("d", driveId).update();
		record R(UUID id, UUID seekerId, String outcome, String note) {
		}
		List<R> rows = jdbc.sql("""
				select id, seeker_id, outcome, outcome_note as note from enrollments
				where drive_id = :d and status = 'CONFIRMED' and outcome is not null and seeker_id is not null
				""").param("d", driveId).query(R.class).list();
		for (R r : rows) {
			notifyResult(r.seekerId(), d, r.id(), r.outcome(), r.note());
		}
		audit.record(new Actor(recruiterId, "RECRUITER"), "RESULTS_PUBLISHED", "DRIVE", driveId, null,
				Map.of("notified", rows.size()));
		return resultsOf(driveId);
	}

	/** Everything about each candidate as CSV, for the hiring team's records. Contact details only for SELECTED. */
	@Transactional
	public String csv(UUID recruiterId, UUID driveId) {
		driveService.owned(recruiterId, driveId, false);
		DriveView v = drives.view(driveId).orElseThrow();
		Map<UUID, String[]> contacts = new HashMap<>();
		jdbc.sql("""
				select e.id, u.email, u.phone from enrollments e join users u on u.id = e.seeker_id
				where e.drive_id = :d and e.outcome = 'SELECTED'
				""").param("d", driveId)
			.query((rs, n) -> contacts.put(rs.getObject(1, UUID.class), new String[] { rs.getString(2), rs.getString(3) }))
			.list();
		ZoneId zone = ZoneId.of(v.timeZone());
		DateTimeFormatter time = DateTimeFormatter.ofPattern("HH:mm", Locale.ENGLISH);
		StringBuilder out = new StringBuilder("\uFEFF"); // so Excel reads UTF-8
		out.append(row("Token", "Name", "Role", "Status", "Slot", "Checked in", "Match score", "Rating", "Outcome",
				"Outcome note", "Panel note", "Degree", "Branch", "Batch", "Percentage", "City", "Experience (months)",
				"Skills", "Email (selected only)", "Phone (selected only)"));
		for (EnrollmentQueries.Enrollee e : queries.roster(recruiterId, driveId).enrollees()) {
			var s = e.seeker();
			String[] c = contacts.getOrDefault(e.id(), new String[2]);
			out.append(row(String.valueOf(e.day().tokenNo()), s == null ? "(account deleted)" : s.name(), e.roleName(),
					e.status(),
					e.slot() == null ? "" : e.slot().startTime().format(time) + "-" + e.slot().endTime().format(time),
					e.day().checkedInAt() == null ? "" : e.day().checkedInAt().atZone(zone).toLocalTime().format(time),
					str(e.scoreOverride() != null ? e.scoreOverride() : e.matchScore()), str(e.day().rating()),
					e.day().outcome(), e.day().outcomeNote(), e.day().panelNote(), s == null ? "" : s.degree(),
					s == null ? "" : s.branch(), s == null ? "" : String.valueOf(s.batchYear()),
					s == null ? "" : str(s.aggregatePct()), s == null ? "" : s.city(),
					s == null ? "" : String.valueOf(s.experienceMonths()),
					s == null ? "" : String.join("; ", s.skills().stream().map(DriveView.Named::name).toList()), c[0], c[1]));
		}
		audit.record(new Actor(recruiterId, "RECRUITER"), "ROSTER_EXPORTED", "DRIVE", driveId, null, Map.of());
		return out.toString();
	}

	// ---------- helpers ----------

	/** Check-in, grading and results belong to a drive's day; a job opening has none (D-84). */
	private static void requireDrive(DriveRow d) {
		if (d.isJob()) {
			throw new ApiException(HttpStatus.CONFLICT, "NOT_A_DRIVE", "Job openings have no check-in or results.");
		}
	}

	private Results resultsOf(UUID driveId) {
		DriveView v = drives.view(driveId).orElseThrow();
		Map<UUID, int[]> counts = new LinkedHashMap<>();
		v.roles().forEach(r -> counts.put(r.id(), new int[5]));
		jdbc.sql("""
				select role_id, (checked_in_at is not null) as checked_in, outcome from enrollments
				where drive_id = :d and status = 'CONFIRMED'
				""").param("d", driveId).query((rs, n) -> {
					int[] c = counts.computeIfAbsent(rs.getObject(1, UUID.class), k -> new int[5]);
					c[0]++;
					if (rs.getBoolean(2)) {
						c[1]++;
					}
					String o = rs.getString(3);
					if (o != null) {
						c[2 + OUTCOMES.indexOf(o)]++;
					}
					return null;
				}).list();
		List<RoleResult> roles = new ArrayList<>();
		int pending = 0;
		for (DriveView.RoleView r : v.roles()) {
			int[] c = counts.get(r.id());
			roles.add(new RoleResult(r.id(), r.name(), r.openings(), c[0], c[1], c[2], c[3], c[4]));
			pending += Math.max(0, c[1] - c[2] - c[3] - c[4]);
		}
		List<Selected> selected = jdbc.sql("""
				select e.token_no, coalesce(p.full_name, '(account deleted)') as name, r.name as role_name, e.rating,
				       e.outcome_note as note
				from enrollments e join drive_roles r on r.id = e.role_id left join seeker_profiles p on p.user_id = e.seeker_id
				where e.drive_id = :d and e.status = 'CONFIRMED' and e.outcome = 'SELECTED'
				order by r.position, e.token_no
				""").param("d", driveId).query(Selected.class).list();
		return new Results(v.resultsPublishedAt(), pending, roles, selected);
	}

	private void notifyResult(UUID seekerId, DriveRow d, UUID enrollmentId, String outcome, String note) {
		String extra = note == null || note.isBlank() ? "" : " Note from the recruiter: " + note.strip();
		switch (outcome) {
			case "SELECTED" -> notifications.notify(seekerId, "RESULT_SELECTED", "Congratulations, you're selected",
					"You've been selected at " + d.title() + ". The recruiter will contact you about next steps." + extra,
					d.id(), enrollmentId);
			case "ON_HOLD" -> notifications.notify(seekerId, "RESULT_ON_HOLD", "Your result: on hold",
					"Your application at " + d.title() + " is on hold. We'll let you know when there's news." + extra,
					d.id(), enrollmentId);
			default -> notifications.notify(seekerId, "RESULT_NOT_SELECTED", "Your result from " + d.title(),
					"Thank you for attending. You weren't selected this time; we hope to see you at a future drive." + extra,
					d.id(), enrollmentId);
		}
	}

	private Map<String, Object> current(UUID id) {
		return jdbc.sql("select rating, panel_note, outcome, outcome_note from enrollments where id = :id")
			.param("id", id)
			.query((rs, n) -> {
				Map<String, Object> m = new LinkedHashMap<>();
				m.put("rating", rs.getObject(1));
				m.put("panel_note", rs.getString(2));
				m.put("outcome", rs.getString(3));
				m.put("outcome_note", rs.getString(4));
				return m;
			}).single();
	}

	private static String clip(String s, int max) {
		String t = s.strip();
		return t.isEmpty() ? null : t.length() > max ? t.substring(0, max) : t;
	}

	private static String str(Object o) {
		return o == null ? "" : o.toString();
	}

	private static String row(String... cells) {
		StringBuilder sb = new StringBuilder();
		for (int i = 0; i < cells.length; i++) {
			if (i > 0) {
				sb.append(',');
			}
			String c = cells[i] == null ? "" : cells[i];
			// Spreadsheets run cells starting with = + - @ as formulas; quote them as text.
			if (!c.isEmpty() && "=+-@".indexOf(c.charAt(0)) >= 0) {
				c = "'" + c;
			}
			sb.append('"').append(c.replace("\"", "\"\"")).append('"');
		}
		return sb.append("\r\n").toString();
	}

}
