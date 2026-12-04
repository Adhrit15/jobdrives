package com.jobdrive.cv;

import java.time.Instant;
import java.util.List;

/**
 * A seeker's CV as the app shows it. {@code textExtracted} is false for scanned or image-only
 * files: no tags could be found, so the seeker is asked to add them by hand.
 */
public record CvView(String fileName, String mime, int sizeBytes, Instant uploadedAt, Instant retentionUntil,
		boolean textExtracted, List<SkillService.Tag> tags) {
}
