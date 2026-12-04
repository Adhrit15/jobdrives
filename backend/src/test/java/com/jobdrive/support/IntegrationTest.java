package com.jobdrive.support;

import java.util.concurrent.ThreadLocalRandom;

import org.junit.jupiter.api.AfterEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.MockMvc;

import com.jobdrive.TestcontainersConfiguration;

/** Base for tests that boot the whole app against Testcontainers Postgres (one shared context). */
@SpringBootTest
@AutoConfigureMockMvc
@Import({ TestcontainersConfiguration.class, AuthTestConfig.class })
public abstract class IntegrationTest {

	@Autowired
	protected MockMvc mvc;

	@Autowired
	protected AuthTestConfig.RecordingOtpDelivery otpOutbox;

	@Autowired
	protected AuthTestConfig.MutableClock clock;

	@AfterEach
	void resetClock() {
		clock.reset();
	}

	/** A fresh valid Indian mobile number, so tests never share rate-limit buckets. */
	protected static String randomMobile() {
		return "9" + String.format("%09d", ThreadLocalRandom.current().nextInt(1_000_000_000));
	}

}
