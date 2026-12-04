package com.jobdrive.taxonomy;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

import org.springframework.stereotype.Component;

/**
 * Finds taxonomy skills mentioned in CV text. An alias matches as a whole word or phrase,
 * ignoring case: "java" matches "Core Java." but not "JavaScript"; "c++" and "c#" keep their
 * symbols. Pure and thread-safe.
 */
@Component
public class SkillTagger {

	/** Characters that continue a token, so a match can't sit next to them. */
	private static final String WORD = "\\p{L}\\p{N}+#";

	private record Matcher(String code, Pattern pattern) {
	}

	private final List<Matcher> matchers = new ArrayList<>();

	public SkillTagger(Taxonomy taxonomy) {
		for (Taxonomy.Skill s : taxonomy.skills()) {
			for (String alias : s.aliases()) {
				String a = alias.toLowerCase(Locale.ROOT).strip();
				// Phrases match across any run of whitespace, so line breaks in a PDF don't matter.
				String body = String.join("\\s+", java.util.Arrays.stream(a.split("\\s+")).map(Pattern::quote).toList());
				matchers.add(new Matcher(s.code(),
						Pattern.compile("(?<![" + WORD + ".])" + body + "(?![" + WORD + "])",
								Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE)));
			}
		}
	}

	/** Skill codes found in the text, in taxonomy order. */
	public Set<String> tag(String text) {
		Set<String> found = new LinkedHashSet<>();
		if (text == null || text.isBlank()) {
			return found;
		}
		for (Matcher m : matchers) {
			if (!found.contains(m.code()) && m.pattern().matcher(text).find()) {
				found.add(m.code());
			}
		}
		return found;
	}

}
