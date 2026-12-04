package com.jobdrive.match;

import static org.assertj.core.api.Assertions.assertThat;

import java.math.BigDecimal;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import org.junit.jupiter.api.Test;

import com.jobdrive.drive.DriveView;
import com.jobdrive.drive.DriveView.Named;

class MatchScorerTest {

	static DriveView.RoleView role(List<String> req, List<String> pref, int minExp, String description) {
		return new DriveView.RoleView(UUID.randomUUID(), "Java Developer", description, 5, minExp, new BigDecimal("60"),
				List.of(new Named("BTECH", "B.Tech")), List.of(), List.of(2025),
				req.stream().map(c -> new Named(c, c)).toList(), pref.stream().map(c -> new Named(c, c)).toList());
	}

	static SeekerFacts seeker(Set<String> skills, int exp, String cv) {
		return new SeekerFacts("BTECH", "B.Tech", "CSE", "Computer Science", 2025, new BigDecimal("72.5"), exp, skills,
				cv != null, cv);
	}

	@Test
	void weightsAreFiftyTwentyFifteenFifteen() {
		var r = role(List.of("JAVA", "SQL"), List.of("SPRING", "DOCKER"), 12, "microservices banking");
		// required 1/2, preferred 1/2, experience 6/12, keywords: java, developer, microservices, banking -> 2/4
		var m = MatchScorer.score(r, "", seeker(Set.of("JAVA", "SPRING"), 6, "java microservices"));
		assertThat(m.requiredPct()).isEqualTo(50);
		assertThat(m.preferredPct()).isEqualTo(50);
		assertThat(m.experiencePct()).isEqualTo(50);
		assertThat(m.keywordPct()).isEqualTo(50);
		assertThat(m.score()).isEqualTo(50);
		assertThat(m.matchedSkills()).extracting(Named::code).containsExactly("JAVA", "SPRING");
		assertThat(m.missingRequired()).extracting(Named::code).containsExactly("SQL");
		assertThat(m.missingPreferred()).extracting(Named::code).containsExactly("DOCKER");
	}

	@Test
	void aPerfectCandidateScores100() {
		var r = role(List.of("JAVA"), List.of("SPRING"), 0, "spring");
		assertThat(MatchScorer.score(r, "", seeker(Set.of("JAVA", "SPRING"), 0, "Java developer, spring")).score())
			.isEqualTo(100);
	}

	@Test
	void missingComponentsShareTheirWeight() {
		// No preferred skills and no CV text: required (0.5) and experience (0.15) are all that count.
		var r = role(List.of("JAVA", "SQL"), List.of(), 0, "");
		var m = MatchScorer.score(r, "", seeker(Set.of("JAVA"), 0, ""));
		assertThat(m.preferredPct()).isEqualTo(-1);
		assertThat(m.keywordPct()).isEqualTo(-1);
		// (0.5*0.5 + 1*0.15) / 0.65 = 0.615
		assertThat(m.score()).isEqualTo(62);
	}

	@Test
	void experienceIsCappedAt100Percent() {
		var r = role(List.of("JAVA"), List.of(), 6, "");
		assertThat(MatchScorer.score(r, "", seeker(Set.of(), 60, "")).experiencePct()).isEqualTo(100);
	}

	@Test
	void eligibilityExplainsEachFailure() {
		var r = role(List.of("JAVA"), List.of(), 0, "");
		var s = new SeekerFacts("BCA", "BCA", "CSE", "CSE", 2023, new BigDecimal("55"), 0, Set.of(), false, null);
		assertThat(Eligibility.reasons(r, s)).containsExactly(
				"This role is for B.Tech graduates. Your degree is BCA.",
				"This role is for the 2025 batch. You pass out in 2023.",
				"This role needs at least 60% aggregate. You have 55%.");
		assertThat(Eligibility.reasons(r, seeker(Set.of(), 0, null))).isEmpty();
	}

}
