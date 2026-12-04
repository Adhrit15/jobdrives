package com.jobdrive.seeker;

import java.math.BigDecimal;
import java.time.Instant;

/** A profile with display names resolved, so the app needs no extra lookups. */
public record ProfileResponse(String fullName, String degreeCode, String degreeName, String degreeOther,
		String branchCode, String branchName, String branchOther, int batchYear, BigDecimal aggregatePct,
		String cityCode, String cityName, String cityOther, int experienceMonths, String experienceSummary,
		Instant updatedAt) {
}
