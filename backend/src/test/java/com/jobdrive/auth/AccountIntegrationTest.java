package com.jobdrive.auth;

import static com.jobdrive.support.Fixtures.json;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import com.jobdrive.support.Api;
import com.jobdrive.support.AuthTestConfig.FakeGoogleIdTokens;
import com.jobdrive.support.IntegrationTest;

/** Self-service accounts (D-71): email + password with an emailed confirmation code, resets, Google. */
class AccountIntegrationTest extends IntegrationTest {

	static final String PASSWORD = "correct-horse-42";

	Api api;

	@BeforeEach
	void setUp() {
		api = new Api(mvc);
	}

	static String email() {
		return "p" + UUID.randomUUID().toString().substring(0, 8) + "@mail.test";
	}

	String signUp(String type, String email) throws Exception {
		return Api.body(api.post("/api/v1/auth/signup", null,
				json(Map.of("accountType", type, "name", "Asha Rao", "email", email, "password", PASSWORD)))
			.andExpect(status().isAccepted())
			.andExpect(jsonPath("$.verificationRequired").value(true)));
	}

	@Test
	void signUpConfirmTheEmailThenSignInWithThePassword() throws Exception {
		String email = email();
		String challenge = Api.read(signUp("SEEKER", email), "$.challengeId");

		// Not confirmed yet: the password is right but sign-in waits for the code.
		api.post("/api/v1/auth/login", null, json(Map.of("email", email, "password", PASSWORD)))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.code").value("EMAIL_NOT_VERIFIED"))
			.andExpect(jsonPath("$.email").value(email));

		api.post("/api/v1/auth/email/verify", null, json(Map.of("challengeId", challenge, "code", otpOutbox.lastCode(email))))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.user.role").value("SEEKER"))
			.andExpect(jsonPath("$.user.displayName").value("Asha Rao"))
			.andExpect(jsonPath("$.user.profileComplete").value(false))
			.andExpect(jsonPath("$.user.hasPassword").value(true));

		api.post("/api/v1/auth/login", null, json(Map.of("email", email.toUpperCase(), "password", PASSWORD)))
			.andExpect(status().isOk());
		api.post("/api/v1/auth/login", null, json(Map.of("email", email, "password", "wrong-password-1")))
			.andExpect(status().isUnauthorized());
	}

	@Test
	void theSameEmailCantSignUpTwiceAndWeakPasswordsAreRefused() throws Exception {
		String email = email();
		signUp("SEEKER", email);
		api.post("/api/v1/auth/signup", null,
				json(Map.of("accountType", "RECRUITER", "name", "X", "email", email, "password", PASSWORD)))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("EMAIL_TAKEN"));
		api.post("/api/v1/auth/signup", null,
				json(Map.of("accountType", "SEEKER", "name", "X", "email", email(), "password", "short")))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.code").value("PASSWORD_TOO_WEAK"));
	}

	@Test
	void aForgottenPasswordIsResetWithAnEmailedCode() throws Exception {
		String email = email();
		String c = Api.read(signUp("SEEKER", email), "$.challengeId");
		api.post("/api/v1/auth/email/verify", null, json(Map.of("challengeId", c, "code", otpOutbox.lastCode(email))));

		String reset = Api.read(Api.body(api.post("/api/v1/auth/password/forgot", null, json(Map.of("email", email)))
			.andExpect(status().isAccepted())), "$.challengeId");
		api.post("/api/v1/auth/password/reset", null, json(Map.of("challengeId", reset, "code", otpOutbox.lastCode(email),
				"newPassword", "another-long-pass-7")))
			.andExpect(status().isOk());
		api.post("/api/v1/auth/login", null, json(Map.of("email", email, "password", "another-long-pass-7")))
			.andExpect(status().isOk());
		api.post("/api/v1/auth/login", null, json(Map.of("email", email, "password", PASSWORD)))
			.andExpect(status().isUnauthorized());

		// Unknown addresses get the same answer, so the form can't be used to find accounts.
		api.post("/api/v1/auth/password/forgot", null, json(Map.of("email", email()))).andExpect(status().isAccepted());
	}

	@Test
	void googleSignInAsksNewPeopleWhatTheyAreHereForThenRemembersThem() throws Exception {
		String email = email();
		String token = FakeGoogleIdTokens.token("sub-" + UUID.randomUUID(), email, "Tanuja Iyer");
		api.post("/api/v1/auth/google", null, json(Map.of("idToken", token)))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("ACCOUNT_TYPE_REQUIRED"))
			.andExpect(jsonPath("$.email").value(email))
			.andExpect(jsonPath("$.name").value("Tanuja Iyer"));
		api.post("/api/v1/auth/google", null, json(Map.of("idToken", token, "accountType", "RECRUITER")))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.user.role").value("RECRUITER"))
			.andExpect(jsonPath("$.user.googleLinked").value(true))
			.andExpect(jsonPath("$.user.membership.status").value("NONE"));
		// Next time no question.
		api.post("/api/v1/auth/google", null, json(Map.of("idToken", token)))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.user.role").value("RECRUITER"));

		api.post("/api/v1/auth/google", null, json(Map.of("idToken", "nonsense"))).andExpect(status().isUnauthorized());
		api.post("/api/v1/auth/google", null,
				json(Map.of("idToken", "google-unverified:s1:" + email() + ":X", "accountType", "SEEKER")))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.code").value("GOOGLE_EMAIL_UNVERIFIED"));
	}

	@Test
	void googleTakesOverAnUnconfirmedSignUpSoASquatterLosesThePassword() throws Exception {
		String email = email();
		signUp("SEEKER", email); // someone registered this address but never confirmed it
		String token = FakeGoogleIdTokens.token("sub-" + UUID.randomUUID(), email, "Real Owner");
		api.post("/api/v1/auth/google", null, json(Map.of("idToken", token)))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.user.hasPassword").value(false));
		api.post("/api/v1/auth/login", null, json(Map.of("email", email, "password", PASSWORD)))
			.andExpect(status().isUnauthorized());
	}

	@Test
	void theSiteConfigSaysWhatSignInCanOffer() throws Exception {
		api.get("/api/v1/public/config", null)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.googleClientId").value("test-client.apps.googleusercontent.com"))
			.andExpect(jsonPath("$.emailCodes").value(true))
			.andExpect(jsonPath("$.googleDrive").value(true));
	}

	@Test
	void theCodeOnlyWorksForTheRightAddress() throws Exception {
		String email = email();
		String c = Api.read(signUp("SEEKER", email), "$.challengeId");
		api.post("/api/v1/auth/email/verify", null, json(Map.of("challengeId", c, "code", "000000")))
			.andExpect(status().isBadRequest());
		assertThat(otpOutbox.lastCode(email)).hasSize(6);
	}

}
