package com.jobdrive.cv;

import java.time.Clock;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.FieldErrorsException;
import com.jobdrive.taxonomy.Taxonomy;

/**
 * A seeker's skill tags (brief: "show the candidate their tags and let them edit them").
 * AUTO tags come from the CV, MANUAL ones the seeker added; removing an AUTO tag hides it so a
 * re-upload doesn't bring it back (D-48).
 */
@Service
public class SkillService {

	static final int MAX_TAGS = 60;

	public record Tag(String code, String name, String category, String source) {
	}

	private final JdbcClient jdbc;
	private final Taxonomy taxonomy;
	private final Clock clock;

	SkillService(JdbcClient jdbc, Taxonomy taxonomy, Clock clock) {
		this.jdbc = jdbc;
		this.taxonomy = taxonomy;
		this.clock = clock;
	}

	@Transactional(readOnly = true)
	public List<Tag> tags(UUID seekerId) {
		return jdbc.sql("select skill_code, source from seeker_skills where seeker_id = :id and not hidden")
			.param("id", seekerId)
			.query((rs, i) -> {
				String code = rs.getString("skill_code");
				var s = taxonomy.find(code);
				return new Tag(code, taxonomy.name(code), s.map(Taxonomy.Skill::category).orElse(""), rs.getString("source"));
			})
			.list()
			.stream()
			.sorted(java.util.Comparator.comparing(Tag::name, String.CASE_INSENSITIVE_ORDER))
			.toList();
	}

	/** Visible tag codes, for eligibility and matching. */
	@Transactional(readOnly = true)
	public Set<String> visibleCodes(UUID seekerId) {
		return new LinkedHashSet<>(jdbc.sql("select skill_code from seeker_skills where seeker_id = :id and not hidden")
			.param("id", seekerId)
			.query(String.class)
			.list());
	}

	/** Replaces the CV-derived tags; manual tags and hidden choices stay. */
	@Transactional
	public void applyAuto(UUID seekerId, Collection<String> codes) {
		jdbc.sql("delete from seeker_skills where seeker_id = :id and source = 'AUTO' and not hidden and not (skill_code = any(:codes))")
			.param("id", seekerId)
			.param("codes", codes.toArray(String[]::new))
			.update();
		for (String code : codes) {
			jdbc.sql("""
					insert into seeker_skills (seeker_id, skill_code, source, hidden, created_at)
					values (:id, :code, 'AUTO', false, :now) on conflict (seeker_id, skill_code) do nothing
					""")
				.param("id", seekerId).param("code", code).param("now", java.sql.Timestamp.from(clock.instant()))
				.update();
		}
	}

	/** The seeker's edit: exactly these tags are visible afterwards. */
	@Transactional
	public List<Tag> setTags(UUID seekerId, List<String> codes) {
		Set<String> wanted = new LinkedHashSet<>(codes);
		Map<String, String> errors = new LinkedHashMap<>();
		if (wanted.size() > MAX_TAGS) {
			errors.put("codes", "Choose at most " + MAX_TAGS + " skills");
		}
		List<String> unknown = wanted.stream().filter(c -> !taxonomy.contains(c)).toList();
		if (!unknown.isEmpty()) {
			errors.put("codes", "Unknown skills: " + String.join(", ", unknown));
		}
		if (!errors.isEmpty()) {
			throw new FieldErrorsException(errors);
		}
		String[] keep = wanted.toArray(String[]::new);
		// Removed AUTO tags are hidden, removed MANUAL tags deleted; kept ones are shown again.
		jdbc.sql("update seeker_skills set hidden = not (skill_code = any(:keep)) where seeker_id = :id and source = 'AUTO'")
			.param("id", seekerId).param("keep", keep).update();
		jdbc.sql("delete from seeker_skills where seeker_id = :id and source = 'MANUAL' and not (skill_code = any(:keep))")
			.param("id", seekerId).param("keep", keep).update();
		for (String code : wanted) {
			jdbc.sql("""
					insert into seeker_skills (seeker_id, skill_code, source, hidden, created_at)
					values (:id, :code, 'MANUAL', false, :now) on conflict (seeker_id, skill_code) do nothing
					""")
				.param("id", seekerId).param("code", code).param("now", java.sql.Timestamp.from(clock.instant()))
				.update();
		}
		return tags(seekerId);
	}

	@Transactional
	public void eraseFor(UUID seekerId) {
		jdbc.sql("delete from seeker_skills where seeker_id = :id").param("id", seekerId).update();
	}

}
