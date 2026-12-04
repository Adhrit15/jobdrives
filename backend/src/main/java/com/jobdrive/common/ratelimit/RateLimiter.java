package com.jobdrive.common.ratelimit;

import java.time.Duration;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.stereotype.Component;

import io.github.bucket4j.Bandwidth;
import io.github.bucket4j.Bucket;
import io.github.bucket4j.ConsumptionProbe;

/**
 * In-memory token-bucket limiter (D-23: single instance for now). Keys are kept in a bounded
 * LRU map so a flood of distinct keys can't exhaust memory; an evicted key simply starts
 * with a full bucket again.
 */
@Component
public class RateLimiter {

	private static final int MAX_KEYS = 100_000;

	private final Map<String, Bucket> buckets = Collections.synchronizedMap(
			new LinkedHashMap<>(1024, 0.75f, true) {
				@Override
				protected boolean removeEldestEntry(Map.Entry<String, Bucket> eldest) {
					return size() > MAX_KEYS;
				}
			});

	/** Consumes one token, or throws {@link RateLimitedException} with the wait time. */
	public void check(String key, RateLimit limit) {
		Bucket bucket = buckets.computeIfAbsent(key + "|" + limit.capacity() + "/" + limit.period(),
				k -> newBucket(limit));
		ConsumptionProbe probe = bucket.tryConsumeAndReturnRemaining(1);
		if (!probe.isConsumed()) {
			throw new RateLimitedException(Duration.ofNanos(probe.getNanosToWaitForRefill()));
		}
	}

	private static Bucket newBucket(RateLimit limit) {
		return Bucket.builder()
			.addLimit(Bandwidth.builder()
				.capacity(limit.capacity())
				.refillIntervally(limit.capacity(), limit.period())
				.build())
			.build();
	}

}
