package com.jobdrive.drive;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/**
 * What a recruiter enters for a job opening (D-84). One job is one role. Applications close at the
 * end of {@code closesOn}, India time. {@code city} may be left out for remote work only.
 */
public record JobInput(
		@NotBlank(message = "Enter the job title") @Size(max = 120, message = "Keep the title under 120 characters") String title,
		@NotBlank(message = "Describe the job") @Size(max = 4000, message = "Keep the description under 4000 characters") String description,
		@NotNull(message = "Choose the job type") EmploymentType employmentType,
		@NotNull(message = "Choose where the work happens") WorkMode workMode,
		String city,
		@Size(max = 100, message = "Keep the pay under 100 characters") String salary,
		@NotNull(message = "Choose the last day to apply") LocalDate closesOn,
		@NotNull(message = "Enter the number of openings") @Min(value = 1, message = "At least 1 opening") @Max(value = 1000, message = "At most 1000 openings") Integer openings,
		@Min(0) @Max(600) Integer minExperienceMonths,
		@DecimalMin(value = "0", message = "Enter a percentage from 0 to 100") @DecimalMax(value = "100", message = "Enter a percentage from 0 to 100") BigDecimal minPct,
		List<String> degrees,
		List<String> branches,
		List<Integer> batchYears,
		@Size(max = 20) List<String> requiredSkills,
		@Size(max = 20) List<String> preferredSkills) {

	public enum EmploymentType {
		FULL_TIME, PART_TIME, INTERNSHIP, CONTRACT
	}

	public enum WorkMode {
		ONSITE, HYBRID, REMOTE
	}

}
