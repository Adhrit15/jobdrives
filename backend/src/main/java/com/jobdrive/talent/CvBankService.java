package com.jobdrive.talent;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.company.StaffAccess;
import com.jobdrive.seeker.ReferenceData;
import com.jobdrive.seeker.ReferenceData.Kind;
import com.jobdrive.taxonomy.Taxonomy;

/**
 * The company's CV bank (D-75): everyone who ever applied to one of its drives or jobs, searchable by
 * keywords in their CV ("java spring bengaluru"). Candidates agreed to share their CV with the
 * company when they applied. Deleted accounts drop out.
 */
@Service
public class CvBankService {

	private final JdbcClient jdbc;
	private final StaffAccess access;
	private final ReferenceData refs;
	private final Taxonomy taxonomy;

	CvBankService(JdbcClient jdbc, StaffAccess access, ReferenceData refs, Taxonomy taxonomy) {
		this.jdbc = jdbc;
		this.access = access;
		this.refs = refs;
		this.taxonomy = taxonomy;
	}

	public record Candidate(UUID seekerId, UUID enrollmentId, String name, String degree, String branch, int batchYear,
			java.math.BigDecimal aggregatePct, String city, int experienceMonths, List<String> skills, String snippet,
			UUID driveId, String driveTitle, Instant driveStartsAt, String lastStatus, String lastOutcome,
			int drivesApplied) {
	}

	public record Page(String query, int total, List<Candidate> candidates) {
	}

	@Transactional(readOnly = true)
	public Page search(UUID recruiterId, String rawQuery, boolean selectedOnly, int limit) {
		UUID company = access.activeCompanyOf(recruiterId);
		String q = rawQuery == null ? "" : rawQuery.strip();
		if (q.length() > 200) {
			q = q.substring(0, 200);
		}
		boolean text = !q.isEmpty();
		String sql = """
				with mine as (
				  select distinct on (e.seeker_id) e.seeker_id, e.id as enrollment_id, d.id as drive_id, d.title,
				         case when d.kind = 'JOB' then e.enrolled_at else d.starts_at end as starts_at, e.status, e.outcome,
				         count(*) over (partition by e.seeker_id) as applied
				  from enrollments e join drives d on d.id = e.drive_id
				  where d.company_id = :c and e.seeker_id is not null %s
				  order by e.seeker_id, case when d.kind = 'JOB' then e.enrolled_at else d.starts_at end desc
				)
				select m.*, p.full_name, p.degree_code, p.degree_other, p.branch_code, p.branch_other, p.batch_year,
				       p.aggregate_pct, p.city_code, p.city_other, p.experience_months, %s as snippet, %s as rank,
				       count(*) over () as total
				from mine m
				join cv_documents cv on cv.seeker_id = m.seeker_id
				join seeker_profiles p on p.user_id = m.seeker_id
				join users u on u.id = m.seeker_id and u.status = 'ACTIVE'
				%s
				order by rank desc, m.starts_at desc
				limit :limit
				""".formatted(selectedOnly ? "and exists (select 1 from enrollments s join drives sd on sd.id = s.drive_id"
						+ " where s.seeker_id = e.seeker_id and sd.company_id = :c and s.outcome = 'SELECTED')" : "",
						text ? "ts_headline('simple', coalesce(cv.extracted_text, ''), websearch_to_tsquery('simple', :q),"
								+ " 'StartSel=«,StopSel=»,MaxWords=22,MinWords=10,MaxFragments=2,FragmentDelimiter= … ')"
								: "null",
						text ? "ts_rank(to_tsvector('simple', coalesce(cv.extracted_text, '')), websearch_to_tsquery('simple', :q))"
								: "0",
						text ? "where to_tsvector('simple', coalesce(cv.extracted_text, '')) @@ websearch_to_tsquery('simple', :q)"
								: "");
		var spec = jdbc.sql(sql).param("c", company).param("limit", Math.max(1, Math.min(limit, 100)));
		if (text) {
			spec = spec.param("q", q);
		}
		int[] total = { 0 };
		List<Candidate> rows = new ArrayList<>(spec.query((rs, n) -> {
			total[0] = rs.getInt("total");
			UUID seeker = rs.getObject("seeker_id", UUID.class);
			return new Candidate(seeker, rs.getObject("enrollment_id", UUID.class), rs.getString("full_name"),
					named(Kind.DEGREE, rs.getString("degree_code"), rs.getString("degree_other")),
					named(Kind.BRANCH, rs.getString("branch_code"), rs.getString("branch_other")), rs.getInt("batch_year"),
					rs.getBigDecimal("aggregate_pct"), named(Kind.CITY, rs.getString("city_code"), rs.getString("city_other")),
					rs.getInt("experience_months"), List.of(), rs.getString("snippet"), rs.getObject("drive_id", UUID.class),
					rs.getString("title"), rs.getTimestamp("starts_at").toInstant(), rs.getString("status"),
					rs.getString("outcome"), rs.getInt("applied"));
		}).list());
		if (!rows.isEmpty()) {
			Map<UUID, List<String>> skills = new HashMap<>();
			jdbc.sql("""
					select seeker_id, skill_code from seeker_skills
					where seeker_id = any(cast(:ids as uuid[])) and not hidden order by skill_code
					""")
				.param("ids", rows.stream().map(c -> c.seekerId().toString()).toArray(String[]::new))
				.query((rs, n) -> skills.computeIfAbsent(rs.getObject(1, UUID.class), k -> new ArrayList<>())
					.add(taxonomy.name(rs.getString(2))))
				.list();
			rows.replaceAll(c -> new Candidate(c.seekerId(), c.enrollmentId(), c.name(), c.degree(), c.branch(),
					c.batchYear(), c.aggregatePct(), c.city(), c.experienceMonths(),
					skills.getOrDefault(c.seekerId(), List.of()), c.snippet(), c.driveId(), c.driveTitle(),
					c.driveStartsAt(), c.lastStatus(), c.lastOutcome(), c.drivesApplied()));
		}
		return new Page(q, total[0], rows);
	}

	private String named(Kind kind, String code, String other) {
		if (other != null) {
			return other;
		}
		return code == null ? null : refs.name(kind, code).orElse(code);
	}

}
