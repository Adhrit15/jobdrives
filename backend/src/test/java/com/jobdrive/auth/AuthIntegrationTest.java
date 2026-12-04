package com.jobdrive.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Duration;
import java.util.UUID;

import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.ResultActions;

import com.jayway.jsonpath.JsonPath;
import com.jobdrive.support.IntegrationTest;

class AuthIntegrationTest extends IntegrationTest {

	private static final String ADMIN_EMAIL = "admin@test.local";
	private static final String ADMIN_PASSWORD = "test-admin-password-123";

	// ---------- helpers ----------

	private ResultActions postJson(String url, String json) throws Exception {
		return mvc.perform(post(url).contentType(MediaType.APPLICATION_JSON).content(json));
	}

	private String requestOtp(String destination) throws Exception {
		String body = postJson("/api/v1/auth/otp/request", "{\"destination\":\"%s\"}".formatted(destination))
			.andExpect(status().isAccepted())
			.andReturn().getResponse().getContentAsString();
		return JsonPath.read(body, "$.challengeId");
	}

	private ResultActions verify(String challengeId, String code) throws Exception {
		return postJson("/api/v1/auth/otp/verify", "{\"challengeId\":\"%s\",\"code\":\"%s\"}".formatted(challengeId, code));
	}

	/** Signs in a seeker by phone and returns the session JSON. */
	private String seekerSession(String mobile) throws Exception {
		return seekerSession(mobile, mobile);
	}

	/** {@code typed} is what the candidate enters; {@code mobile} is the bare 10 digits. */
	private String seekerSession(String typed, String mobile) throws Exception {
		String challenge = requestOtp(typed);
		return verify(challenge, otpOutbox.lastCode("+91" + mobile)).andExpect(status().isOk())
			.andReturn().getResponse().getContentAsString();
	}

	private String adminSession() throws Exception {
		return postJson("/api/v1/auth/login", "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(ADMIN_EMAIL, ADMIN_PASSWORD))
			.andExpect(status().isOk())
			.andReturn().getResponse().getContentAsString();
	}

	private static String wrongCode(String code) {
		return code.equals("000000") ? "111111" : "000000";
	}

	// ---------- seeker OTP ----------

	@Nested
	class SeekerOtp {

		@Test
		void phoneSignInCreatesSeekerAndIssuesWorkingTokens() throws Exception {
			String mobile = randomMobile();
			String session = seekerSession(mobile);

			assertThat((String) JsonPath.read(session, "$.user.role")).isEqualTo("SEEKER");
			assertThat((String) JsonPath.read(session, "$.user.phone")).isEqualTo("+91" + mobile);
			assertThat((Integer) JsonPath.read(session, "$.expiresIn")).isEqualTo(900);
			String access = JsonPath.read(session, "$.accessToken");

			mvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + access))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.phone").value("+91" + mobile));
		}

		@Test
		void secondSignInReturnsSameUser() throws Exception {
			String mobile = randomMobile();
			String first = JsonPath.read(seekerSession(mobile), "$.user.id");
			String second = JsonPath.read(seekerSession(" 0" + mobile, mobile), "$.user.id");
			assertThat(second).isEqualTo(first);
		}

		@Test
		void emailSignInIsCaseInsensitive() throws Exception {
			String local = "cand" + UUID.randomUUID().toString().substring(0, 8);
			String challenge = requestOtp(local.toUpperCase() + "@College.EDU");
			verify(challenge, otpOutbox.lastCode(local + "@college.edu"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.user.email").value(local + "@college.edu"));
		}

		@Test
		void invalidDestinationIsRejected() throws Exception {
			postJson("/api/v1/auth/otp/request", "{\"destination\":\"12345\"}")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("DESTINATION_INVALID"));
		}

		@Test
		void wrongCodeFailsAndFiveWrongAttemptsLockTheChallenge() throws Exception {
			String mobile = randomMobile();
			String challenge = requestOtp(mobile);
			String code = otpOutbox.lastCode("+91" + mobile);

			for (int i = 0; i < 5; i++) {
				verify(challenge, wrongCode(code)).andExpect(status().isBadRequest())
					.andExpect(jsonPath("$.code").value("OTP_INVALID"));
			}
			verify(challenge, code).andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("OTP_INVALID"));
		}

		@Test
		void expiredCodeFails() throws Exception {
			String mobile = randomMobile();
			String challenge = requestOtp(mobile);
			clock.advance(Duration.ofMinutes(5).plusSeconds(1));
			verify(challenge, otpOutbox.lastCode("+91" + mobile)).andExpect(status().isBadRequest());
		}

		@Test
		void codeCannotBeReused() throws Exception {
			String mobile = randomMobile();
			String challenge = requestOtp(mobile);
			String code = otpOutbox.lastCode("+91" + mobile);
			verify(challenge, code).andExpect(status().isOk());
			verify(challenge, code).andExpect(status().isBadRequest());
		}

		@Test
		void malformedCodeIsAValidationError() throws Exception {
			verify(UUID.randomUUID().toString(), "12ab")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
				.andExpect(jsonPath("$.errors.code").value("The code has 6 digits"));
		}

		@Test
		void fourthRequestForSameNumberWithin15MinutesIsRateLimited() throws Exception {
			String mobile = randomMobile();
			for (int i = 0; i < 3; i++) {
				requestOtp(mobile);
			}
			postJson("/api/v1/auth/otp/request", "{\"destination\":\"%s\"}".formatted(mobile))
				.andExpect(status().isTooManyRequests())
				.andExpect(header().string("Retry-After", matchesPattern("\\d+")))
				.andExpect(jsonPath("$.code").value("RATE_LIMITED"));
		}

		@Test
		void staffEmailNeverReceivesAnOtp() throws Exception {
			String challenge = requestOtp(ADMIN_EMAIL);
			assertThat(otpOutbox.lastCode(ADMIN_EMAIL)).isNull();
			verify(challenge, "123456").andExpect(status().isBadRequest());
		}

	}

	// ---------- staff password login ----------

	@Nested
	class StaffLogin {

		@Test
		void bootstrapAdminCanSignIn() throws Exception {
			String session = adminSession();
			assertThat((String) JsonPath.read(session, "$.user.role")).isEqualTo("ADMIN");
		}

		@Test
		void emailIsCaseInsensitive() throws Exception {
			postJson("/api/v1/auth/login", "{\"email\":\" ADMIN@test.local\",\"password\":\"%s\"}".formatted(ADMIN_PASSWORD))
				.andExpect(status().isOk());
		}

		@Test
		void wrongPasswordAndUnknownEmailGiveTheSameError() throws Exception {
			postJson("/api/v1/auth/login", "{\"email\":\"%s\",\"password\":\"nope-nope-nope\"}".formatted(ADMIN_EMAIL))
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.code").value("LOGIN_FAILED"));
			postJson("/api/v1/auth/login", "{\"email\":\"nobody@test.local\",\"password\":\"nope-nope-nope\"}")
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.code").value("LOGIN_FAILED"));
		}

		@Test
		void seekersCannotUsePasswordLogin() throws Exception {
			String local = "s" + UUID.randomUUID().toString().substring(0, 8) + "@test.local";
			verify(requestOtp(local), otpOutbox.lastCode(local)).andExpect(status().isOk());
			postJson("/api/v1/auth/login", "{\"email\":\"%s\",\"password\":\"anything-at-all\"}".formatted(local))
				.andExpect(status().isUnauthorized());
		}

	}

	// ---------- sessions ----------

	@Nested
	class Sessions {

		@Test
		void refreshRotatesTokens() throws Exception {
			String session = seekerSession(randomMobile());
			String refresh = JsonPath.read(session, "$.refreshToken");

			String rotated = postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"%s\"}".formatted(refresh))
				.andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
			assertThat((String) JsonPath.read(rotated, "$.refreshToken")).isNotEqualTo(refresh);
			assertThat((String) JsonPath.read(rotated, "$.user.role")).isEqualTo("SEEKER");
		}

		@Test
		void reusingARotatedRefreshTokenRevokesTheWholeLogin() throws Exception {
			String refresh = JsonPath.read(seekerSession(randomMobile()), "$.refreshToken");
			String rotated = JsonPath.read(postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"%s\"}".formatted(refresh))
				.andReturn().getResponse().getContentAsString(), "$.refreshToken");

			// An attacker replays the old token...
			postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"%s\"}".formatted(refresh))
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.code").value("REFRESH_INVALID"));
			// ...so the legitimate newer token stops working too.
			postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"%s\"}".formatted(rotated))
				.andExpect(status().isUnauthorized());
		}

		@Test
		void expiredRefreshTokenFails() throws Exception {
			String refresh = JsonPath.read(seekerSession(randomMobile()), "$.refreshToken");
			clock.advance(Duration.ofDays(30).plusSeconds(1));
			postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"%s\"}".formatted(refresh))
				.andExpect(status().isUnauthorized());
		}

		@Test
		void logoutRevokesRefreshToken() throws Exception {
			String refresh = JsonPath.read(seekerSession(randomMobile()), "$.refreshToken");
			postJson("/api/v1/auth/logout", "{\"refreshToken\":\"%s\"}".formatted(refresh)).andExpect(status().isNoContent());
			postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"%s\"}".formatted(refresh))
				.andExpect(status().isUnauthorized());
		}

		@Test
		void tamperedAccessTokenIsRejected() throws Exception {
			String access = JsonPath.read(seekerSession(randomMobile()), "$.accessToken");
			String tampered = access.substring(0, access.length() - 2) + (access.endsWith("AA") ? "BB" : "AA");
			mvc.perform(get("/api/v1/me").header("Authorization", "Bearer " + tampered))
				.andExpect(status().isUnauthorized());
		}

	}

	// ---------- roles and CORS ----------

	@Nested
	class RolesAndCors {

		@Test
		void seekerCannotReachAdminRoutes() throws Exception {
			String access = JsonPath.read(seekerSession(randomMobile()), "$.accessToken");
			mvc.perform(get("/api/v1/admin/companies").header("Authorization", "Bearer " + access))
				.andExpect(status().isForbidden());
			mvc.perform(get("/api/v1/recruiter/drives").header("Authorization", "Bearer " + access))
				.andExpect(status().isForbidden());
		}

		@Test
		void adminPassesTheAdminRouteGuard() throws Exception {
			String access = JsonPath.read(adminSession(), "$.accessToken");
			// No admin endpoints exist until step 1.2, so getting past security means a 404.
			mvc.perform(get("/api/v1/admin/companies").header("Authorization", "Bearer " + access))
				.andExpect(status().isNotFound());
			mvc.perform(get("/api/v1/seeker/profile").header("Authorization", "Bearer " + access))
				.andExpect(status().isForbidden());
		}

		@Test
		void flutterWebDevOriginIsAllowed() throws Exception {
			mvc.perform(options("/api/v1/auth/login")
				.header("Origin", "http://localhost:54321")
				.header("Access-Control-Request-Method", "POST")
				.header("Access-Control-Request-Headers", "content-type"))
				.andExpect(status().isOk())
				.andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:54321"));
		}

		@Test
		void unknownOriginIsRefused() throws Exception {
			mvc.perform(options("/api/v1/auth/login")
				.header("Origin", "https://evil.example")
				.header("Access-Control-Request-Method", "POST"))
				.andExpect(status().isForbidden());
		}

	}

}
