package com.jobdrive.match;

import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

import com.jobdrive.drive.DriveView;

/**
 * The transparent profile match from /docs/scoring.md:
 * 50% required skills, 20% preferred skills, 15% experience fit, 15% keyword overlap. A
 * component with nothing to measure gives its weight to the others in proportion (D-13).
 * Pure and deterministic.
 */
public final class MatchScorer {

	public static final double W_REQUIRED = 0.50;
	public static final double W_PREFERRED = 0.20;
	public static final double W_EXPERIENCE = 0.15;
	public static final double W_KEYWORDS = 0.15;

	private static final Pattern SPLIT = Pattern.compile("[^\\p{L}\\p{N}+#]+");

	private static final Set<String> STOP = Set.of("the", "and", "for", "with", "you", "your", "our", "are", "will",
			"from", "this", "that", "have", "has", "who", "all", "any", "can", "per", "not", "but", "into", "about",
			"role", "roles", "job", "jobs", "work", "working", "team", "candidates", "candidate", "drive", "walk",
			"freshers", "fresher", "experience", "years", "year", "required", "good", "should", "must", "able",
			"also", "etc", "using", "use", "they", "their", "them", "more", "other", "than", "then", "was", "were",
			"bring", "please", "need", "needs", "like", "well", "new");

	private MatchScorer() {
	}

	public record Match(int score, int requiredPct, int preferredPct, int experiencePct, int keywordPct,
			List<DriveView.Named> matchedSkills, List<DriveView.Named> missingRequired,
			List<DriveView.Named> missingPreferred) {
	}

	public static Match score(DriveView.RoleView role, String driveDescription, SeekerFacts s) {
		List<DriveView.Named> req = role.requiredSkills();
		List<DriveView.Named> pref = role.preferredSkills();

		double required = req.isEmpty() ? Double.NaN : fraction(req, s.skills());
		double preferred = pref.isEmpty() ? Double.NaN : fraction(pref, s.skills());
		double experience = role.minExperienceMonths() <= 0 ? 1.0
				: Math.min(1.0, (double) s.experienceMonths() / role.minExperienceMonths());

		Set<String> keywords = keywords(role.name() + " " + (role.description().isBlank() ? driveDescription : role.description()));
		String text = s.cvText() == null ? "" : s.cvText();
		double kw = keywords.isEmpty() || text.isBlank() ? Double.NaN : keywordOverlap(keywords, tokens(text));

		double weight = 0;
		double sum = 0;
		double[][] parts = { { required, W_REQUIRED }, { preferred, W_PREFERRED }, { experience, W_EXPERIENCE },
				{ kw, W_KEYWORDS } };
		for (double[] p : parts) {
			if (!Double.isNaN(p[0])) {
				weight += p[1];
				sum += p[0] * p[1];
			}
		}
		int score = weight == 0 ? 0 : (int) Math.round(100 * sum / weight);

		List<DriveView.Named> matched = new java.util.ArrayList<>();
		req.stream().filter(n -> s.skills().contains(n.code())).forEach(matched::add);
		pref.stream().filter(n -> s.skills().contains(n.code())).forEach(matched::add);
		return new Match(score, pct(required), pct(preferred), pct(experience), pct(kw), List.copyOf(matched),
				req.stream().filter(n -> !s.skills().contains(n.code())).toList(),
				pref.stream().filter(n -> !s.skills().contains(n.code())).toList());
	}

	/** Null-safe percent, or -1 when the component didn't apply. */
	private static int pct(double v) {
		return Double.isNaN(v) ? -1 : (int) Math.round(v * 100);
	}

	private static double fraction(List<DriveView.Named> wanted, Set<String> have) {
		return (double) wanted.stream().filter(n -> have.contains(n.code())).count() / wanted.size();
	}

	static Set<String> keywords(String text) {
		Set<String> out = new LinkedHashSet<>();
		for (String t : tokens(text)) {
			if (t.length() >= 3 && !STOP.contains(t) && !t.chars().allMatch(Character::isDigit)) {
				out.add(t);
			}
		}
		return out;
	}

	private static Set<String> tokens(String text) {
		Set<String> out = new HashSet<>();
		for (String t : SPLIT.split(text.toLowerCase(Locale.ROOT))) {
			if (!t.isEmpty()) {
				out.add(t);
			}
		}
		return out;
	}

	private static double keywordOverlap(Set<String> keywords, Set<String> cvTokens) {
		return (double) keywords.stream().filter(cvTokens::contains).count() / keywords.size();
	}

}
