package com.jobdrive.enrollment;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore;
import com.jobdrive.drive.DriveView;
import com.jobdrive.drive.InterviewSlot;
import com.jobdrive.drive.SeekerDriveService;
import com.jobdrive.seeker.ReferenceData;
import com.jobdrive.seeker.ReferenceData.Kind;
import com.jobdrive.taxonomy.Taxonomy;

/** Read models: the recruiter's live roster and the seeker's own enrollments. */
@Service
public class EnrollmentQueries implements SeekerDriveService.EnrollmentLookup {

	/** One enrollee as the recruiter sees them (brief, feature 9). {@code seeker} is null once anonymised. */
	public record Enrollee(UUID id, UUID driveId, UUID roleId, String roleName, String status, Instant enrolledAt,
			Integer matchScore, Integer scoreOverride, String overrideReason, boolean shortlisted,
			boolean reconfirmationRequested, boolean reconfirmed, Integer waitlistPosition, int unreadMessages,
			Seeker seeker, InterviewSlot slot, Day day) {
	}

	/** Drive day and result (D-73). {@code outcome}: SELECTED, ON_HOLD or NOT_SELECTED; private notes. */
	public record Day(int tokenNo, Instant checkedInAt, Integer rating, String panelNote, String outcome,
			String outcomeNote) {

		static Day read(java.sql.ResultSet rs) throws java.sql.SQLException {
			java.sql.Timestamp in = rs.getTimestamp("checked_in_at");
			return new Day(rs.getInt("token_no"), in == null ? null : in.toInstant(),
					rs.getObject("rating", Integer.class), rs.getString("panel_note"), rs.getString("outcome"),
					rs.getString("outcome_note"));
		}

	}

	public record Seeker(String name, String degree, String branch, int batchYear, BigDecimal aggregatePct,
			String city, int experienceMonths, String experienceSummary, List<DriveView.Named> skills, boolean hasCv) {
	}

	public record Roster(DriveView drive, Map<String, Integer> counts, List<Enrollee> enrollees) {
	}

	/** The seeker's view of one of their enrollments, with the drive. */
	public record Mine(UUID id, String status, String roleName, Instant enrolledAt, Integer waitlistPosition,
			boolean reconfirmationDue, boolean reconfirmed, String withdrawReason, InterviewSlot slot, DriveView drive,
			int tokenNo, boolean checkedIn, String result, String resultNote) {
	}

	private final JdbcClient jdbc;
	private final DriveStore drives;
	private final DriveService driveService;
	private final ReferenceData refs;
	private final Taxonomy taxonomy;

	EnrollmentQueries(JdbcClient jdbc, DriveStore drives, DriveService driveService, ReferenceData refs,
			Taxonomy taxonomy) {
		this.jdbc = jdbc;
		this.drives = drives;
		this.driveService = driveService;
		this.refs = refs;
		this.taxonomy = taxonomy;
	}

	private static final String SELECT = """
			select e.id, e.drive_id, e.role_id, r.name as role_name, e.status, e.enrolled_at, e.match_score,
			       e.score_override, e.override_reason, e.shortlisted, e.reconfirm_requested_at, e.reconfirmed_at,
			       e.token_no, e.checked_in_at, e.rating, e.panel_note, e.outcome, e.outcome_note,
			       e.seeker_id, p.full_name, p.degree_code, p.degree_other, p.branch_code, p.branch_other, p.batch_year,
			       p.aggregate_pct, p.city_code, p.city_other, p.experience_months, p.experience_summary,
			       (cv.id is not null) as has_cv, %s,
			       case when e.status = 'WAITLISTED' then
			         (select cast(count(*) + 1 as int) from enrollments w where w.drive_id = e.drive_id and w.status = 'WAITLISTED'
			            and w.enrolled_at < e.enrolled_at) end as waitlist_position,
			       (select count(*) from enrollment_messages m where m.enrollment_id = e.id and m.sender_role = 'SEEKER'
			          and m.created_at > coalesce((select max(created_at) from enrollment_messages x
			                                        where x.enrollment_id = e.id and x.sender_role = 'RECRUITER'), 'epoch')) as unread
			from enrollments e
			join drive_roles r on r.id = e.role_id
			left join seeker_profiles p on p.user_id = e.seeker_id
			left join cv_documents cv on cv.seeker_id = e.seeker_id
			left join interview_slots sl on sl.id = e.slot_id
			""".formatted(InterviewSlot.columns("sl"));

	@Transactional(readOnly = true)
	public Roster roster(UUID recruiterId, UUID driveId) {
		driveService.owned(recruiterId, driveId, false);
		List<Enrollee> list = enrollees("e.drive_id = :d order by sl.position nulls last, e.enrolled_at",
				Map.of("d", driveId));
		Map<String, Integer> counts = new LinkedHashMap<>();
		for (String s : List.of("CONFIRMED", "PENDING", "WAITLISTED", "REJECTED", "WITHDRAWN")) {
			counts.put(s, 0);
		}
		list.forEach(e -> counts.merge(e.status(), 1, Integer::sum));
		return new Roster(drives.view(driveId).orElseThrow(), counts, list);
	}

	/** One row, for live updates. */
	@Transactional(readOnly = true)
	public Optional<Enrollee> enrollee(UUID enrollmentId) {
		List<Enrollee> l = enrollees("e.id = :id", Map.of("id", enrollmentId));
		return l.isEmpty() ? Optional.empty() : Optional.of(l.getFirst());
	}

	private record Raw(Enrollee enrollee, UUID seekerId) {
	}

	private List<Enrollee> enrollees(String where, Map<String, ?> params) {
		var spec = jdbc.sql(SELECT + " where " + where);
		for (var p : params.entrySet()) {
			spec = spec.param(p.getKey(), p.getValue());
		}
		List<Raw> rows = spec.query((rs, n) -> {
			UUID seekerId = rs.getObject("seeker_id", UUID.class);
			Seeker s = null;
			if (seekerId != null && rs.getString("full_name") != null) {
				String degree = rs.getString("degree_other") != null ? rs.getString("degree_other")
						: refs.name(Kind.DEGREE, rs.getString("degree_code")).orElse(rs.getString("degree_code"));
				String branch = rs.getString("branch_other") != null ? rs.getString("branch_other")
						: refs.name(Kind.BRANCH, rs.getString("branch_code")).orElse(rs.getString("branch_code"));
				String city = rs.getString("city_other") != null ? rs.getString("city_other")
						: refs.name(Kind.CITY, rs.getString("city_code")).orElse(rs.getString("city_code"));
				s = new Seeker(rs.getString("full_name"), degree, branch, rs.getInt("batch_year"),
						rs.getBigDecimal("aggregate_pct"), city, rs.getInt("experience_months"),
						rs.getString("experience_summary"), List.of(), rs.getBoolean("has_cv"));
			}
			return new Raw(new Enrollee(rs.getObject("id", UUID.class), rs.getObject("drive_id", UUID.class),
					rs.getObject("role_id", UUID.class), rs.getString("role_name"), rs.getString("status"),
					rs.getTimestamp("enrolled_at").toInstant(), rs.getObject("match_score", Integer.class),
					rs.getObject("score_override", Integer.class), rs.getString("override_reason"),
					rs.getBoolean("shortlisted"), rs.getTimestamp("reconfirm_requested_at") != null,
					rs.getTimestamp("reconfirmed_at") != null, rs.getObject("waitlist_position", Integer.class),
					rs.getInt("unread"), s, InterviewSlot.read(rs), Day.read(rs)), s == null ? null : seekerId);
		}).list();
		String[] ids = rows.stream().map(Raw::seekerId).filter(java.util.Objects::nonNull).map(UUID::toString)
			.distinct().toArray(String[]::new);
		Map<UUID, List<DriveView.Named>> skills = new HashMap<>();
		if (ids.length > 0) {
			jdbc.sql("""
					select seeker_id, skill_code from seeker_skills
					where seeker_id = any(cast(:ids as uuid[])) and not hidden order by skill_code
					""")
				.param("ids", ids)
				.query((rs, n) -> skills.computeIfAbsent(rs.getObject(1, UUID.class), k -> new java.util.ArrayList<>())
					.add(new DriveView.Named(rs.getString(2), taxonomy.name(rs.getString(2)))))
				.list();
		}
		return rows.stream().map(r -> {
			Enrollee e = r.enrollee();
			if (e.seeker() == null) {
				return e;
			}
			Seeker s = e.seeker();
			Seeker withSkills = new Seeker(s.name(), s.degree(), s.branch(), s.batchYear(), s.aggregatePct(), s.city(),
					s.experienceMonths(), s.experienceSummary(), skills.getOrDefault(r.seekerId(), List.of()), s.hasCv());
			return new Enrollee(e.id(), e.driveId(), e.roleId(), e.roleName(), e.status(), e.enrolledAt(), e.matchScore(),
					e.scoreOverride(), e.overrideReason(), e.shortlisted(), e.reconfirmationRequested(), e.reconfirmed(),
					e.waitlistPosition(), e.unreadMessages(), withSkills, e.slot(), e.day());
		}).toList();
	}

	/** The seeker behind an enrollment, for CV links; empty once anonymised. */
	@Transactional(readOnly = true)
	public Optional<UUID> seekerOf(UUID enrollmentId) {
		return jdbc.sql("select seeker_id from enrollments where id = :id").param("id", enrollmentId)
			.query(UUID.class)
			.optional();
	}

	@Transactional(readOnly = true)
	public List<Mine> mine(UUID seekerId) {
		record R(UUID id, UUID driveId, String status, String role, Instant at, Integer pos, boolean due,
				boolean reconfirmed, String withdrawReason, InterviewSlot slot, int token, boolean checkedIn,
				String result, String resultNote) {
		}
		List<R> rows = jdbc.sql("""
				select e.id, e.drive_id, e.status, r.name, e.enrolled_at, e.withdraw_reason, %s, e.token_no,
				       e.checked_in_at is not null as checked_in,
				       case when d.results_published_at is not null then e.outcome end as result,
				       case when d.results_published_at is not null then e.outcome_note end as result_note,
				       e.reconfirm_requested_at is not null and e.reconfirmed_at is null and e.status = 'CONFIRMED' as due,
				       e.reconfirmed_at is not null as reconfirmed,
				       case when e.status = 'WAITLISTED' then
				         (select cast(count(*) + 1 as int) from enrollments w where w.drive_id = e.drive_id and w.status = 'WAITLISTED'
				            and w.enrolled_at < e.enrolled_at) end as pos
				from enrollments e join drive_roles r on r.id = e.role_id join drives d on d.id = e.drive_id
				left join interview_slots sl on sl.id = e.slot_id
				where e.seeker_id = :s
				order by case when d.kind = 'JOB' then e.enrolled_at else d.starts_at end desc, e.enrolled_at desc
				""".formatted(InterviewSlot.columns("sl")))
			.param("s", seekerId)
			.query((rs, n) -> new R(rs.getObject("id", UUID.class), rs.getObject("drive_id", UUID.class),
					rs.getString("status"), rs.getString("name"), rs.getTimestamp("enrolled_at").toInstant(),
					(Integer) (Integer) rs.getObject("pos", Integer.class), rs.getBoolean("due"), rs.getBoolean("reconfirmed"),
					rs.getString("withdraw_reason"), InterviewSlot.read(rs), rs.getInt("token_no"),
					rs.getBoolean("checked_in"), rs.getString("result"), rs.getString("result_note")))
			.list();
		Map<UUID, DriveView> views = new HashMap<>();
		drives.views(rows.stream().map(R::driveId).distinct().toList()).forEach(v -> views.put(v.id(), v));
		return rows.stream()
			.map(r -> new Mine(r.id(), r.status(), r.role(), r.at(), r.pos(), r.due(), r.reconfirmed(), r.withdrawReason(),
					r.slot(), views.get(r.driveId()), r.token(), r.checkedIn(), r.result(), r.resultNote()))
			.toList();
	}

	/** Latest enrollment per drive, preferring an active one. */
	@Override
	public Map<UUID, SeekerDriveService.MyEnrollment> forSeeker(UUID seekerId, List<UUID> driveIds) {
		if (driveIds.isEmpty()) {
			return Map.of();
		}
		Map<UUID, SeekerDriveService.MyEnrollment> out = new HashMap<>();
		jdbc.sql("""
				select distinct on (e.drive_id) e.id, e.drive_id, e.role_id, r.name, e.status, %s, e.token_no,
				       e.checked_in_at is not null as checked_in,
				       case when d.results_published_at is not null then e.outcome end as result,
				       case when d.results_published_at is not null then e.outcome_note end as result_note,
				       e.reconfirm_requested_at is not null and e.reconfirmed_at is null and e.status = 'CONFIRMED' as due,
				       case when e.status = 'WAITLISTED' then
				         (select cast(count(*) + 1 as int) from enrollments w where w.drive_id = e.drive_id and w.status = 'WAITLISTED'
				            and w.enrolled_at < e.enrolled_at) end as pos
				from enrollments e join drive_roles r on r.id = e.role_id join drives d on d.id = e.drive_id
				left join interview_slots sl on sl.id = e.slot_id
				where e.seeker_id = :s and e.drive_id = any(cast(:ids as uuid[]))
				order by e.drive_id, (e.status in ('PENDING', 'CONFIRMED', 'WAITLISTED')) desc, e.enrolled_at desc
				""".formatted(InterviewSlot.columns("sl")))
			.param("s", seekerId)
			.param("ids", driveIds.stream().map(UUID::toString).toArray(String[]::new))
			.query((rs, n) -> out.put(rs.getObject("drive_id", UUID.class),
					new SeekerDriveService.MyEnrollment(rs.getObject("id", UUID.class), rs.getObject("role_id", UUID.class),
							rs.getString("name"), rs.getString("status"), (Integer) (Integer) rs.getObject("pos", Integer.class),
							rs.getBoolean("due"), InterviewSlot.read(rs), rs.getInt("token_no"), rs.getBoolean("checked_in"),
							rs.getString("result"), rs.getString("result_note"))))
			.list();
		return out;
	}

}
