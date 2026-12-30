package com.jobdrive.drive;

import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.match.Eligibility;
import com.jobdrive.match.MatchScorer;
import com.jobdrive.match.SeekerFacts;
import com.jobdrive.match.SeekerFactsService;

/** Seekers' view of open drives: eligibility and profile match per role, with filters. */
@Service
public class SeekerDriveService {

	public record RoleFit(UUID roleId, boolean eligible, List<String> reasons, MatchScorer.Match match) {
	}

	/** {@code bestScore} is the highest match among roles the seeker is eligible for (null without a CV). */
	public record SeekerDrive(DriveView drive, List<RoleFit> fits, Integer bestScore, boolean eligibleForAny,
			MyEnrollment myEnrollment) {
	}

	/** The seeker's own enrollment in a drive, if any. */
	/** {@code result} and {@code resultNote} appear once the recruiter publishes results (D-73). */
	public record MyEnrollment(UUID id, UUID roleId, String roleName, String status, Integer waitlistPosition,
			boolean reconfirmationDue, InterviewSlot slot, int tokenNo, boolean checkedIn, String result,
			String resultNote) {
	}

	/** Lets the enrollment module add the seeker's own enrollments without a cycle. */
	public interface EnrollmentLookup {
		Map<UUID, MyEnrollment> forSeeker(UUID seekerId, List<UUID> driveIds);
	}

	public record Filters(String role, String city, LocalDate from, LocalDate to, boolean eligibleOnly, String sort,
			KindFilter kind) {
	}

	public record Browse(boolean hasCv, List<SeekerDrive> drives) {
	}

	/** Walk-in drives, job openings or both (D-84). Left out, clients from before jobs get drives only. */
	public enum KindFilter {
		DRIVE, JOB, ALL;

		boolean accepts(DriveView d) {
			return this == ALL || d.isJob() == (this == JOB);
		}
	}

	/** A remote job has no city, so it shows for every city. */
	static boolean inCity(DriveView d, String city) {
		return city == null || city.isBlank() || d.venueCity().isEmpty() || d.venueCity().equals(city);
	}

	private final DriveStore store;
	private final SeekerFactsService facts;
	private final List<EnrollmentLookup> lookups;

	SeekerDriveService(DriveStore store, SeekerFactsService facts, List<EnrollmentLookup> lookups) {
		this.store = store;
		this.facts = facts;
		this.lookups = lookups;
	}

	@Transactional(readOnly = true)
	public Browse browse(UUID seekerId, Filters f) {
		SeekerFacts s = facts.load(seekerId).orElseThrow(SeekerFactsService::profileRequired);
		List<DriveView> open = store.views(store.openIds());
		String q = f.role() == null ? "" : f.role().strip().toLowerCase(Locale.ROOT);
		List<DriveView> shown = open.stream()
			.filter(d -> q.isEmpty() || d.title().toLowerCase(Locale.ROOT).contains(q)
					|| d.roles().stream().anyMatch(r -> r.name().toLowerCase(Locale.ROOT).contains(q)))
			.filter(d -> f.kind().accepts(d))
			.filter(d -> inCity(d, f.city()))
			.filter(d -> f.from() == null || !d.date().isBefore(f.from()))
			.filter(d -> f.to() == null || !d.date().isAfter(f.to()))
			.toList();
		Map<UUID, MyEnrollment> mine = mine(seekerId, shown.stream().map(DriveView::id).toList());
		List<SeekerDrive> out = shown.stream()
			.map(d -> evaluate(d, s, mine.get(d.id())))
			.filter(sd -> !f.eligibleOnly() || sd.eligibleForAny())
			.sorted(order(s.hasCv() && !"date".equals(f.sort())))
			.toList();
		return new Browse(s.hasCv(), out);
	}

	@Transactional(readOnly = true)
	public SeekerDrive one(UUID seekerId, UUID driveId) {
		SeekerFacts s = facts.load(seekerId).orElseThrow(SeekerFactsService::profileRequired);
		DriveView d = store.view(driveId).filter(v -> !"DRAFT".equals(v.status())).orElseThrow(DriveService::notFound);
		MyEnrollment me = mine(seekerId, List.of(driveId)).get(driveId);
		// Closed drives stay visible to people enrolled in them, and by direct link.
		return evaluate(d, s, me);
	}

	private Map<UUID, MyEnrollment> mine(UUID seekerId, List<UUID> driveIds) {
		return lookups.stream()
			.map(l -> l.forSeeker(seekerId, driveIds))
			.flatMap(m -> m.entrySet().stream())
			.collect(java.util.stream.Collectors.toMap(Map.Entry::getKey, Map.Entry::getValue, (a, b) -> a));
	}

	public static SeekerDrive evaluate(DriveView d, SeekerFacts s, MyEnrollment me) {
		List<RoleFit> fits = d.roles().stream().map(r -> {
			List<String> reasons = Eligibility.reasons(r, s);
			MatchScorer.Match m = s.hasCv() ? MatchScorer.score(r, d.description(), s) : null;
			return new RoleFit(r.id(), reasons.isEmpty(), reasons, m);
		}).toList();
		Integer best = fits.stream()
			.filter(RoleFit::eligible)
			.map(RoleFit::match)
			.filter(java.util.Objects::nonNull)
			.map(MatchScorer.Match::score)
			.max(Integer::compare)
			.orElse(null);
		return new SeekerDrive(d, fits, best, fits.stream().anyMatch(RoleFit::eligible), me);
	}

	private static Comparator<SeekerDrive> order(boolean byMatch) {
		Comparator<SeekerDrive> byDate = Comparator.comparing((SeekerDrive sd) -> sd.drive().startsAt());
		if (!byMatch) {
			return byDate;
		}
		Function<SeekerDrive, Integer> best = sd -> sd.bestScore() == null ? -1 : sd.bestScore();
		return Comparator.comparing(best).reversed().thenComparing(byDate);
	}

}
