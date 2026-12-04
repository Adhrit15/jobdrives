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

	/** Signs a seeker in by OTP (creating the account on first use); returns the session JSON. */
	protected String seekerSession(String mobile) throws Exception {
		Api api = new Api(mvc);
		String challenge = Api.read(Api.body(api.post("/api/v1/auth/otp/request", null,
				"{\"destination\":\"%s\"}".formatted(mobile))), "$.challengeId");
		return Api.body(api.post("/api/v1/auth/otp/verify", null,
				"{\"challengeId\":\"%s\",\"code\":\"%s\"}".formatted(challenge, otpOutbox.lastCode("+91" + mobile))));
	}

	/** A fresh valid Indian mobile number, so tests never share rate-limit buckets. */
	protected static String randomMobile() {
		return "9" + String.format("%09d", ThreadLocalRandom.current().nextInt(1_000_000_000));
	}

}
