package com.jobdrive.common.ratelimit;

import java.time.Duration;

/** {@code capacity} requests per {@code period}, refilled all at once at the end of the period. */
public record RateLimit(int capacity, Duration period) {
}
