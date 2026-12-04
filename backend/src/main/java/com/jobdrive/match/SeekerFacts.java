package com.jobdrive.match;

import java.math.BigDecimal;
import java.util.Set;

/**
 * What eligibility and scoring know about a seeker. {@code cvText} is null without a CV, and
 * empty for a scanned CV with no text.
 */
public record SeekerFacts(String degreeCode, String degreeName, String branchCode, String branchName, int batchYear,
		BigDecimal aggregatePct, int experienceMonths, Set<String> skills, boolean hasCv, String cvText) {
}
