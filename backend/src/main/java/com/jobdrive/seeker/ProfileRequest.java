package com.jobdrive.seeker;

import java.math.BigDecimal;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/**
 * Create or replace a seeker's profile. Messages are shown under the matching form field.
 * The {@code *Other} fields are required when the code is {@code OTHER} and ignored otherwise.
 */
public record ProfileRequest(
		@NotBlank(message = "Enter your full name") @Size(max = 80, message = "Use at most 80 characters") String fullName,
		@NotBlank(message = "Choose your degree") String degreeCode,
		@Size(max = 60, message = "Use at most 60 characters") String degreeOther,
		@NotBlank(message = "Choose your branch") String branchCode,
		@Size(max = 60, message = "Use at most 60 characters") String branchOther,
		@NotNull(message = "Enter your year of passing") Integer batchYear,
		@NotNull(message = "Enter your aggregate percentage")
		@DecimalMin(value = "0", message = "Enter a percentage from 0 to 100")
		@DecimalMax(value = "100", message = "Enter a percentage from 0 to 100")
		@Digits(integer = 3, fraction = 2, message = "Use at most 2 decimal places") BigDecimal aggregatePct,
		@NotBlank(message = "Choose your city") String cityCode,
		@Size(max = 60, message = "Use at most 60 characters") String cityOther,
		@Min(value = 0, message = "Experience can't be negative")
		@Max(value = 600, message = "Enter at most 50 years") Integer experienceMonths,
		@Size(max = 500, message = "Use at most 500 characters") String experienceSummary) {
}
