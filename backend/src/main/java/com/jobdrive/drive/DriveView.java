package com.jobdrive.drive;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;

/**
 * A drive as recruiters and seekers see it. Local date and times are in {@code timeZone}. A job opening
 * (kind JOB, D-84) uses the same shape: {@code date} is the last day to apply, and the venue is empty.
 */
public record DriveView(UUID id, UUID companyId, String companyName, String title, String description,
		String venueName, String venueAddress, String venueCity, String venueCityName, String timeZone,
		LocalDate date, LocalTime startTime, LocalTime reportingTime, LocalTime endTime, Instant startsAt,
		Instant reportingAt, Instant endsAt, int slotSize, int enrollmentCap, String approvalMode, String status, String closeReason, int activeCount, int slotsLeft,
		List<RoleView> roles, List<Faq> faqs, Instant createdAt, String whatToBring, String selectionProcess,
		String contactNote, String mapUrl, Instant resultsPublishedAt, String kind, String employmentType,
		String workMode, String salary) {

	public record Named(String code, String name) {
	}

	public record RoleView(UUID id, String name, String description, int openings, int minExperienceMonths,
			BigDecimal minPct, List<Named> degrees, List<Named> branches, List<Integer> batchYears,
			List<Named> requiredSkills, List<Named> preferredSkills) {
	}

	public record Faq(String question, String answer) {
	}

	@com.fasterxml.jackson.annotation.JsonIgnore
	public boolean isJob() {
		return "JOB".equals(kind);
	}

	public boolean isOpen() {
		return "OPEN".equals(status);
	}

	public RoleView role(UUID roleId) {
		return roles.stream().filter(r -> r.id().equals(roleId)).findFirst().orElse(null);
	}

}
