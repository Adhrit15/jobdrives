package com.jobdrive.seeker;

import java.time.Clock;
import java.time.ZoneId;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * The controlled code lists behind profiles and eligibility rules (D-10, D-12): degrees,
 * branches and cities. Only active codes can be chosen; retired codes still resolve to a name
 * so old profiles keep displaying.
 */
@Service
public class ReferenceData {

	/** Profiles and drives are entered in Indian time (D-08). */
	static final ZoneId ZONE = ZoneId.of("Asia/Kolkata");

	/** Batch years accepted: from this many years ago (D-42)... */
	static final int BATCH_YEARS_BACK = 30;

	/** ...to this many years ahead, for students who haven't graduated yet. */
	static final int BATCH_YEARS_AHEAD = 4;

	public static final String OTHER = "OTHER";

	public enum Kind {
		DEGREE("degrees"), BRANCH("branches"), CITY("cities");

		private final String table;

		Kind(String table) {
			this.table = table;
		}
	}

	/** {@code group} is the degree level (UG, PG…) or the city's state; null for branches. */
	public record Option(String code, String name, String group) {
	}

	public record YearRange(int min, int max) {
		public boolean contains(int year) {
			return year >= min && year <= max;
		}
	}

	public record ProfileOptions(List<Option> degrees, List<Option> branches, List<Option> cities, YearRange batchYears) {
	}

	private final JdbcClient jdbc;
	private final Clock clock;

	ReferenceData(JdbcClient jdbc, Clock clock) {
		this.jdbc = jdbc;
		this.clock = clock;
	}

	@Transactional(readOnly = true)
	public ProfileOptions profileOptions() {
		return new ProfileOptions(active(Kind.DEGREE), active(Kind.BRANCH), active(Kind.CITY), batchYears());
	}

	public YearRange batchYears() {
		int now = clock.instant().atZone(ZONE).getYear();
		return new YearRange(now - BATCH_YEARS_BACK, now + BATCH_YEARS_AHEAD);
	}

	@Transactional(readOnly = true)
	public boolean isActive(Kind kind, String code) {
		return jdbc.sql("select count(*) from " + kind.table + " where code = :code and active")
			.param("code", code)
			.query(Integer.class)
			.single() > 0;
	}

	@Transactional(readOnly = true)
	public Optional<String> name(Kind kind, String code) {
		return jdbc.sql("select name from " + kind.table + " where code = :code")
			.param("code", code)
			.query(String.class)
			.optional();
	}

	private List<Option> active(Kind kind) {
		String group = switch (kind) {
			case DEGREE -> "level";
			case CITY -> "state";
			case BRANCH -> "null";
		};
		return jdbc.sql("select code, name, " + group + " as grp from " + kind.table
				+ " where active order by sort_order, name")
			.query((rs, i) -> new Option(rs.getString("code"), rs.getString("name"), rs.getString("grp")))
			.list();
	}

}
