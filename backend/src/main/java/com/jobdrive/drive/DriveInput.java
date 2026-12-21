package com.jobdrive.drive;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;

import jakarta.validation.Valid;
import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/**
 * What a recruiter enters for a drive. Date and times are local to the drive's time zone
 * (D-08); the server turns them into instants. Interviews run from {@code startTime} to
 * {@code endTime} (default: eight hours after the start) in slots of about {@code slotSize}
 * people (default 10), D-70.
 */
public record DriveInput(
		@NotBlank(message = "Enter a title") @Size(max = 120, message = "Keep the title under 120 characters") String title,
		@NotBlank(message = "Describe the drive") @Size(max = 4000, message = "Keep the description under 4000 characters") String description,
		@NotBlank(message = "Enter the venue name") @Size(max = 160) String venueName,
		@NotBlank(message = "Enter the venue address") @Size(max = 400) String venueAddress,
		@NotBlank(message = "Choose the city") String venueCity,
		@NotNull(message = "Choose the date") LocalDate date,
		@NotNull(message = "Choose the start time") LocalTime startTime,
		@NotNull(message = "Choose the reporting time") LocalTime reportingTime,
		LocalTime endTime,
		@NotNull(message = "Enter the enrollment cap") @Min(value = 1, message = "The cap must be at least 1") @Max(value = 5000, message = "The cap can be at most 5000") Integer enrollmentCap,
		ApprovalMode approvalMode,
		@Min(value = 1, message = "Put at least 1 person in each slot") @Max(value = 100, message = "Put at most 100 people in each slot") Integer slotSize,
		@NotEmpty(message = "Add at least one role") @Size(max = 10, message = "A drive can have at most 10 roles") List<@Valid RoleInput> roles,
		@Size(max = 30, message = "A drive can have at most 30 FAQs") List<@Valid FaqInput> faqs,
		// What candidates want to know before the day (D-74). All optional.
		@Size(max = 1000, message = "Keep this under 1000 characters") String whatToBring,
		@Size(max = 1000, message = "Keep this under 1000 characters") String selectionProcess,
		@Size(max = 300, message = "Keep this under 300 characters") String contactNote,
		@Size(max = 500, message = "Keep the link under 500 characters") String mapUrl) {

	public enum ApprovalMode {
		AUTO, MANUAL
	}

	public record RoleInput(
			@NotBlank(message = "Enter the role name") @Size(max = 120) String name,
			@Size(max = 2000) String description,
			@NotNull(message = "Enter the number of openings") @Min(value = 1, message = "At least 1 opening") @Max(1000) Integer openings,
			@Min(0) @Max(600) Integer minExperienceMonths,
			@DecimalMin(value = "0", message = "Enter a percentage from 0 to 100") @DecimalMax(value = "100", message = "Enter a percentage from 0 to 100") BigDecimal minPct,
			List<String> degrees,
			List<String> branches,
			List<Integer> batchYears,
			@Size(max = 20) List<String> requiredSkills,
			@Size(max = 20) List<String> preferredSkills) {
	}

	public record FaqInput(
			@NotBlank(message = "Enter the question") @Size(max = 300) String question,
			@NotBlank(message = "Enter the answer") @Size(max = 2000) String answer) {
	}

}
