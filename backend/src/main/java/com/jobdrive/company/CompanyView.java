package com.jobdrive.company;

import java.time.Instant;
import java.util.UUID;

public record CompanyView(UUID id, String name, String slug, boolean active, long recruiterCount, Instant createdAt) {

	static CompanyView of(Company c, long recruiterCount) {
		return new CompanyView(c.getId(), c.getName(), c.getSlug(), c.isActive(), recruiterCount, c.getCreatedAt());
	}

}
