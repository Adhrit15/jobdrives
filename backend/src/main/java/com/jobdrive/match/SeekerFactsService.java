package com.jobdrive.match;

import java.util.HashSet;
import java.util.Optional;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.ApiException;
import com.jobdrive.cv.SkillService;
import com.jobdrive.seeker.ReferenceData;
import com.jobdrive.seeker.ReferenceData.Kind;

@Service
public class SeekerFactsService {

	private final JdbcClient jdbc;
	private final SkillService skills;
	private final ReferenceData refs;

	SeekerFactsService(JdbcClient jdbc, SkillService skills, ReferenceData refs) {
		this.jdbc = jdbc;
		this.skills = skills;
		this.refs = refs;
	}

	public static ApiException profileRequired() {
		return new ApiException(HttpStatus.CONFLICT, "PROFILE_REQUIRED", "Complete your profile first.");
	}

	@Transactional(readOnly = true)
	public Optional<SeekerFacts> load(UUID seekerId) {
		record Row(String degree, String degreeOther, String branch, String branchOther, int year,
				java.math.BigDecimal pct, int exp) {
		}
		Optional<Row> row = jdbc.sql("""
				select degree_code, degree_other, branch_code, branch_other, batch_year, aggregate_pct, experience_months
				from seeker_profiles where user_id = :id
				""")
			.param("id", seekerId)
			.query((rs, n) -> new Row(rs.getString(1), rs.getString(2), rs.getString(3), rs.getString(4), rs.getInt(5),
					rs.getBigDecimal(6), rs.getInt(7)))
			.optional();
		if (row.isEmpty()) {
			return Optional.empty();
		}
		Row r = row.get();
		Optional<String> cvText = jdbc.sql("select coalesce(extracted_text, '') from cv_documents where seeker_id = :id")
			.param("id", seekerId)
			.query(String.class)
			.optional();
		String degreeName = r.degreeOther() != null ? r.degreeOther() : refs.name(Kind.DEGREE, r.degree()).orElse(r.degree());
		String branchName = r.branchOther() != null ? r.branchOther() : refs.name(Kind.BRANCH, r.branch()).orElse(r.branch());
		return Optional.of(new SeekerFacts(r.degree(), degreeName, r.branch(), branchName, r.year(), r.pct(), r.exp(),
				new HashSet<>(skills.visibleCodes(seekerId)), cvText.isPresent(), cvText.orElse(null)));
	}

}
