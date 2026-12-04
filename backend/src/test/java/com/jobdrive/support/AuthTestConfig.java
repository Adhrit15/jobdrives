package com.jobdrive.support;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;

import com.jobdrive.auth.otp.Destination;
import com.jobdrive.auth.otp.OtpDelivery;

/** Test doubles: capture sent OTPs instead of logging them, and a clock tests can move. */
@TestConfiguration(proxyBeanMethods = false)
public class AuthTestConfig {

	@Bean
	@Primary
	RecordingOtpDelivery recordingOtpDelivery() {
		return new RecordingOtpDelivery();
	}

	@Bean
	@Primary
	MutableClock mutableClock() {
		return new MutableClock();
	}

	public static class RecordingOtpDelivery implements OtpDelivery {

		private final Map<String, String> lastCodeByDestination = new ConcurrentHashMap<>();

		@Override
		public void deliver(Destination destination, String code) {
			lastCodeByDestination.put(destination.value(), code);
		}

		public String lastCode(String normalisedDestination) {
			return lastCodeByDestination.get(normalisedDestination);
		}

	}

	public static class MutableClock extends Clock {

		private volatile Duration offset = Duration.ZERO;

		public void advance(Duration d) {
			offset = offset.plus(d);
		}

		public void reset() {
			offset = Duration.ZERO;
		}

		@Override
		public Instant instant() {
			return Instant.now().plus(offset);
		}

		@Override
		public ZoneId getZone() {
			return ZoneOffset.UTC;
		}

		@Override
		public Clock withZone(ZoneId zone) {
			throw new UnsupportedOperationException();
		}

	}

}
