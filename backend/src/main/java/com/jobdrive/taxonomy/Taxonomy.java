package com.jobdrive.taxonomy;

import java.io.IOException;
import java.io.InputStream;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.constructor.SafeConstructor;

/**
 * The versioned skill taxonomy (D-15), read from {@code taxonomy/skills.v1.yaml} in the
 * repository and mirrored into the {@code skills} table so tags can reference it.
 */
@Component
public class Taxonomy {

	public static final String RESOURCE = "taxonomy/skills.v1.yaml";

	public record Skill(String code, String name, String category, List<String> aliases) {
	}

	private final String version;
	private final Map<String, Skill> byCode;

	Taxonomy(JdbcClient jdbc, TransactionTemplate tx) throws IOException {
		Map<String, Object> root;
		try (InputStream in = new ClassPathResource(RESOURCE).getInputStream()) {
			root = new Yaml(new SafeConstructor(new LoaderOptions())).load(in);
		}
		this.version = String.valueOf(root.get("version"));
		Map<String, Skill> map = new LinkedHashMap<>();
		@SuppressWarnings("unchecked")
		List<Map<String, Object>> skills = (List<Map<String, Object>>) root.get("skills");
		for (Map<String, Object> s : skills) {
			@SuppressWarnings("unchecked")
			List<Object> aliases = (List<Object>) s.get("aliases");
			Skill skill = new Skill(String.valueOf(s.get("code")), String.valueOf(s.get("name")),
					String.valueOf(s.get("category")), aliases.stream().map(String::valueOf).toList());
			if (map.put(skill.code(), skill) != null) {
				throw new IllegalStateException("Duplicate skill code in taxonomy: " + skill.code());
			}
		}
		this.byCode = Map.copyOf(map);
		this.ordered = List.copyOf(map.values());
		// Keep the table in step with the file; Flyway has already run by the time beans start.
		tx.executeWithoutResult(status -> {
			for (Skill s : ordered) {
				jdbc.sql("""
						insert into skills (code, name, category, taxonomy_version, active)
						values (:code, :name, :category, :version, true)
						on conflict (code) do update set name = excluded.name, category = excluded.category,
						    taxonomy_version = excluded.taxonomy_version, active = true
						""")
					.param("code", s.code()).param("name", s.name()).param("category", s.category())
					.param("version", version)
					.update();
			}
		});
	}

	private final List<Skill> ordered;

	public String version() {
		return version;
	}

	public List<Skill> skills() {
		return ordered;
	}

	public Optional<Skill> find(String code) {
		return Optional.ofNullable(byCode.get(code));
	}

	public boolean contains(String code) {
		return byCode.containsKey(code);
	}

	public String name(String code) {
		Skill s = byCode.get(code);
		return s == null ? code : s.name();
	}

}
