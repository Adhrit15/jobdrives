package com.jobdrive.demo;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.net.URI;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.MockMvc;

import com.jobdrive.TestcontainersConfiguration;
import com.jobdrive.support.Api;

/**
 * The public demo (D-68): codes come back to the app, demo accounts and drives exist at startup,
 * and CVs kept in the database are only reachable through a genuine, unexpired signed link.
 * Its own context and database, with the real OTP delivery (LOG) and the database CV storage.
 */
@SpringBootTest(properties = { "jobdrive.demo.enabled=true", "jobdrive.storage.type=DATABASE" })
@AutoConfigureMockMvc
@Import(TestcontainersConfiguration.class)
class DemoModeIntegrationTest {

	@Autowired
	MockMvc mvc;

	private Api api() {
		return new Api(mvc);
	}

	private String seekerToken(String destination) throws Exception {
		String requested = Api.body(api().post("/api/v1/auth/otp/request", null,
				"{\"destination\":\"%s\"}".formatted(destination)).andExpect(status().isAccepted())
			.andExpect(jsonPath("$.demoCode").isString()));
		String session = Api.body(api().post("/api/v1/auth/otp/verify", null,
				"{\"challengeId\":\"%s\",\"code\":\"%s\"}".formatted(Api.read(requested, "$.challengeId"),
						Api.read(requested, "$.demoCode")))
			.andExpect(status().isOk()));
		return Api.read(session, "$.accessToken");
	}

	@Test
	void anyoneCanSignInWithTheCodeShownInTheApp() throws Exception {
		assertThat(seekerToken("someone.new@example.com")).isNotBlank();
	}

	@Test
	void publishedStaffAccountsWork() throws Exception {
		assertThat(api().login(DemoData.ADMIN_EMAIL, DemoData.ADMIN_PASSWORD)).isNotBlank();
		assertThat(api().login(DemoData.RECRUITER_EMAIL, DemoData.RECRUITER_PASSWORD)).isNotBlank();
	}

	@Test
	void demoSeekerHasAProfileACvAndOpenDrives() throws Exception {
		String token = seekerToken(DemoData.SEEKER_EMAIL);
		api().get("/api/v1/seeker/profile", token).andExpect(status().isOk())
			.andExpect(jsonPath("$.fullName").value("Aarav Mehta"));
		List<String> titles = Api.read(Api.body(api().get("/api/v1/seeker/drives", token).andExpect(status().isOk())),
				"$..title");
		assertThat(titles).contains("Freshers walk-in: Java and Technical Support", "Data and testing walk-in");

		URI link = URI.create(Api.read(Api.body(api().get("/api/v1/seeker/cv/url", token)), "$.url"));
		String pathAndQuery = link.getRawPath() + "?" + link.getRawQuery();
		mvc.perform(get(URI.create(pathAndQuery))).andExpect(status().isOk())
			.andExpect(header().string("Content-Type", "application/pdf"))
			.andExpect(header().string("Cache-Control", "no-store"));

		String tampered = pathAndQuery.replaceAll("e=\\d+", "e=9999999999");
		mvc.perform(get(URI.create(tampered))).andExpect(status().isNotFound());
	}

	@Test
	void webAppFilesArePublicButTheApiIsNot() throws Exception {
		mvc.perform(get("/index.html")).andExpect(status().isNotFound()); // no web build in tests, but not 401
		mvc.perform(get("/api/v1/seeker/profile")).andExpect(status().isUnauthorized());
		mvc.perform(get("/actuator/info")).andExpect(status().isUnauthorized());
	}

}
