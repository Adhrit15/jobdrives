package com.jobdrive.company;

import static com.jobdrive.support.Fixtures.json;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import com.jobdrive.support.Api;
import com.jobdrive.support.AuthTestConfig.FakeGoogleIdTokens;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/** Companies register themselves; recruiters ask to join; admins approve (D-72, D-77). */
class MembershipIntegrationTest extends IntegrationTest {

	Api api;
	Fixtures fx;

	@BeforeEach
	void setUp() {
		api = new Api(mvc);
		fx = new Fixtures(this);
	}

	/** A recruiter account with no company yet (signed up with Google). */
	String newRecruiter(String name) throws Exception {
		String email = "r" + UUID.randomUUID().toString().substring(0, 8) + "@hire.test";
		return Api.read(Api.body(api.post("/api/v1/auth/google", null, json(Map.of("idToken",
				FakeGoogleIdTokens.token("s-" + UUID.randomUUID(), email, name), "accountType", "RECRUITER")))),
				"$.accessToken");
	}

	String me(String token) throws Exception {
		return Api.body(api.get("/api/v1/me", token).andExpect(status().isOk()));
	}

	@Test
	void thePlatformOwnerRunsTheirOwnCompanyFromTheStart() throws Exception {
		String admin = fx.admin();
		api.get("/api/v1/me", admin)
			.andExpect(jsonPath("$.role").value("ADMIN"))
			.andExpect(jsonPath("$.displayName").value("Test Admin"))
			.andExpect(jsonPath("$.companyName").value("Platform Owner Co"))
			.andExpect(jsonPath("$.membership.companyAdmin").value(true))
			.andExpect(jsonPath("$.membership.companyApproval").value("APPROVED"));
		// ...and can create drives for it.
		api.post("/api/v1/recruiter/drives", admin, json(Fixtures.drive())).andExpect(status().isCreated());
	}

	@Test
	void aRecruiterAsksToJoinAndTheCompanyAdminApproves() throws Exception {
		String admin = fx.admin();
		String companyId = Api.read(me(admin), "$.companyId");
		String tanuja = newRecruiter("Tanuja");

		api.get("/api/v1/company/directory?q=platform owner", tanuja)
			.andExpect(jsonPath("$[0].name").value("Platform Owner Co"));
		api.post("/api/v1/company/join", tanuja, json(Map.of("companyId", companyId, "jobTitle", "Talent partner")))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("PENDING"));
		// Waiting: no drives yet.
		api.post("/api/v1/recruiter/drives", tanuja, json(Fixtures.drive()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.code").value("MEMBERSHIP_PENDING"));

		// The company admin hears about it and sees the request in Team.
		api.get("/api/v1/notifications", admin).andExpect(jsonPath("$.items[0].kind").value("JOIN_REQUEST"))
			.andExpect(jsonPath("$.items[0].title").value("Recruiter wants to join Platform Owner Co"));
		String team = Api.body(api.get("/api/v1/company/team", admin).andExpect(status().isOk()));
		String tanujaId = Api.read(me(tanuja), "$.id");
		String status = Api.read(team, "$.members[?(@.userId == '" + tanujaId + "')].status").toString();
		org.assertj.core.api.Assertions.assertThat(status).contains("PENDING");

		api.post("/api/v1/company/team/" + tanujaId, admin, json(Map.of("decision", "APPROVE")))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("ACTIVE"));
		api.get("/api/v1/notifications", tanuja).andExpect(jsonPath("$.items[0].kind").value("MEMBERSHIP_APPROVED"));
		api.post("/api/v1/recruiter/drives", tanuja, json(Fixtures.drive())).andExpect(status().isCreated());

		// An ordinary member can't approve anyone.
		String other = newRecruiter("Someone");
		api.post("/api/v1/company/join", other, json(Map.of("companyId", companyId))).andExpect(status().isOk());
		api.post("/api/v1/company/team/" + Api.read(me(other), "$.id"), tanuja, json(Map.of("decision", "APPROVE")))
			.andExpect(status().isNotFound());
	}

	@Test
	void aNewCompanyWaitsForThePlatformAdminThenItsFounderRunsIt() throws Exception {
		String founder = newRecruiter("Founder Person");
		String name = "Acme " + UUID.randomUUID().toString().substring(0, 6);
		api.post("/api/v1/company/register", founder, json(Map.of("name", name, "website", "acme.example")))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("ACTIVE"))
			.andExpect(jsonPath("$.companyAdmin").value(true))
			.andExpect(jsonPath("$.companyApproval").value("PENDING"));
		api.post("/api/v1/recruiter/drives", founder, json(Fixtures.drive()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.code").value("COMPANY_PENDING"));
		// Not listed for others to join until approved.
		api.get("/api/v1/company/directory?q=" + name, newRecruiter("X")).andExpect(jsonPath("$.length()").value(0));

		String admin = fx.admin();
		api.get("/api/v1/notifications", admin).andExpect(jsonPath("$.items[0].kind").value("COMPANY_REQUEST"));
		String companyId = Api.read(me(founder), "$.companyId");
		api.post("/api/v1/admin/companies/" + companyId + "/approve", admin, null).andExpect(status().isOk());
		api.post("/api/v1/admin/companies/" + companyId + "/approve", admin, null).andExpect(status().isConflict());

		api.get("/api/v1/me", founder).andExpect(jsonPath("$.membership.companyApproval").value("APPROVED"))
			.andExpect(jsonPath("$.membership.website").doesNotExist());
		api.post("/api/v1/recruiter/drives", founder, json(Fixtures.drive())).andExpect(status().isCreated());

		// The same name can't be registered twice.
		api.post("/api/v1/company/register", newRecruiter("Copycat"), json(Map.of("name", name)))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("COMPANY_EXISTS"));
	}

	@Test
	void aDeclinedRecruiterCanAskAgainElsewhereAndRemovedOnesLoseAccess() throws Exception {
		String admin = fx.admin();
		String companyId = Api.read(me(admin), "$.companyId");
		String r = newRecruiter("Ravi");
		String id = Api.read(me(r), "$.id");
		api.post("/api/v1/company/join", r, json(Map.of("companyId", companyId)));
		api.post("/api/v1/company/team/" + id, admin, json(Map.of("decision", "REJECT")))
			.andExpect(jsonPath("$.status").value("REJECTED"));
		api.get("/api/v1/me", r).andExpect(jsonPath("$.membership.status").value("REJECTED"));
		api.post("/api/v1/company/join", r, json(Map.of("companyId", companyId))).andExpect(status().isOk());
		api.post("/api/v1/company/team/" + id, admin, json(Map.of("decision", "APPROVE")));
		api.post("/api/v1/company/team/" + id, admin, json(Map.of("decision", "REMOVE")))
			.andExpect(jsonPath("$.status").value("REMOVED"));
		api.post("/api/v1/recruiter/drives", r, json(Fixtures.drive()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.code").value("NOT_A_MEMBER"));
	}

	@Test
	void seekersCantTouchCompanies() throws Exception {
		api.get("/api/v1/company/directory", fx.seeker()).andExpect(status().isForbidden());
	}

}
