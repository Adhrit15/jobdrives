package com.jobdrive.common.ratelimit;

import java.time.Duration;

import org.springframework.http.HttpStatus;

import com.jobdrive.common.ApiException;

public class RateLimitedException extends ApiException {

	private final Duration retryAfter;

	public RateLimitedException(Duration retryAfter) {
		super(HttpStatus.TOO_MANY_REQUESTS, "RATE_LIMITED", "Too many attempts. Please wait "
				+ humanise(retryAfter) + " and try again.");
		this.retryAfter = retryAfter;
	}

	public Duration getRetryAfter() {
		return retryAfter;
	}

	private static String humanise(Duration d) {
		long minutes = (long) Math.ceil(d.toSeconds() / 60.0);
		if (minutes <= 1) {
			return "a minute";
		}
		return minutes + " minutes";
	}

}
