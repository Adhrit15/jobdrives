package com.jobdrive.common.ratelimit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Duration;

import org.junit.jupiter.api.Test;

class RateLimiterTest {

	private final RateLimiter limiter = new RateLimiter();
	private final RateLimit threePer15Min = new RateLimit(3, Duration.ofMinutes(15));

	@Test
	void allowsCapacityThenRejectsWithRetryAfter() {
		for (int i = 0; i < 3; i++) {
			limiter.check("k", threePer15Min);
		}
		assertThatThrownBy(() -> limiter.check("k", threePer15Min))
			.isInstanceOfSatisfying(RateLimitedException.class, e -> {
				assertThat(e.getRetryAfter()).isPositive().isLessThanOrEqualTo(Duration.ofMinutes(15));
				assertThat(e.getCode()).isEqualTo("RATE_LIMITED");
			});
	}

	@Test
	void keysAreIndependent() {
		for (int i = 0; i < 3; i++) {
			limiter.check("a", threePer15Min);
		}
		limiter.check("b", threePer15Min);
	}

}
