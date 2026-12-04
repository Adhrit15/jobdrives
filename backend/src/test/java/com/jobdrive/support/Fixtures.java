package com.jobdrive.support;

import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import tools.jackson.databind.json.JsonMapper;

/** Builds companies, recruiters, seekers and drives through the real API. */
public class Fixtures {

	public static final String ADMIN_EMAIL = "Admin@Test.Local";
	public static final String ADMIN_PASSWORD = "test-admin-password-123";
	public static final String STAFF_PASSWORD = "a-new-long-password-42";

	private static final JsonMapper JSON = JsonMapper.builder().build();

	private final Api api;
	private final IntegrationTest test;

	public Fixtures(IntegrationTest test) {
		this.test = test;
		this.api = new Api(test.mvc);
	}

	public static String json(Object o) {
		return JSON.writeValueAsString(o);
	}

	public String admin() throws Exception {
		return Api.read(api.login(ADMIN_EMAIL, ADMIN_PASSWORD), "$.accessToken");
	}

	public String company(String admin) throws Exception {
		String name = "Co " + UUID.randomUUID().toString().substring(0, 8);
		return Api.read(Api.body(api.post("/api/v1/admin/companies", admin, json(Map.of("name", name)))
			.andExpect(status().isCreated())), "$.id");
	}

	/** A recruiter of the company who has set their own password; returns the access token. */
	public String recruiter(String admin, String companyId) throws Exception {
		String email = "r" + UUID.randomUUID().toString().substring(0, 8) + "@company.test";
		String created = Api.body(api.post("/api/v1/admin/recruiters", admin,
				json(Map.of("companyId", companyId, "displayName", "Priya Sharma", "email", email)))
			.andExpect(status().isCreated()));
		String temp = Api.read(created, "$.temporaryPassword");
		String tempAccess = Api.read(api.login(email, temp), "$.accessToken");
		return Api.read(Api.body(api.post("/api/v1/me/password", tempAccess,
				json(Map.of("currentPassword", temp, "newPassword", STAFF_PASSWORD)))
			.andExpect(status().isOk())), "$.accessToken");
	}

	/** A recruiter of a brand-new company. */
	public String recruiter() throws Exception {
		String admin = admin();
		return recruiter(admin, company(admin));
	}

	public static Map<String, Object> profile(Object... overrides) {
		Map<String, Object> p = new LinkedHashMap<>();
		p.put("fullName", "Ravi Kumar");
		p.put("degreeCode", "BTECH");
		p.put("branchCode", "CSE");
		p.put("batchYear", LocalDate.now(ZoneId.of("Asia/Kolkata")).getYear());
		p.put("aggregatePct", 72.5);
		p.put("cityCode", "BENGALURU");
		p.put("experienceMonths", 0);
		for (int i = 0; i < overrides.length; i += 2) {
			p.put((String) overrides[i], overrides[i + 1]);
		}
		return p;
	}

	/** A seeker with a saved profile; returns the access token. */
	public String seeker(Object... profileOverrides) throws Exception {
		String token = Api.read(test.seekerSession(IntegrationTest.randomMobile()), "$.accessToken");
		api.put("/api/v1/seeker/profile", token, json(profile(profileOverrides))).andExpect(status().isOk());
		return token;
	}

	/** A seeker with a profile and a CV mentioning Java, SQL and Spring. */
	public String seekerWithCv(Object... profileOverrides) throws Exception {
		String token = seeker(profileOverrides);
		test.mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/api/v1/seeker/cv")
			.file(new org.springframework.mock.web.MockMultipartFile("file", "cv.pdf", "application/pdf",
					com.jobdrive.cv.CvIntegrationTest.pdf("Skills: Core Java, SQL, Spring Boot", "Java developer intern")))
			.param("consent", "true")
			.header("Authorization", "Bearer " + token)).andExpect(status().isOk());
		return token;
	}

	public static Map<String, Object> role(String name, Object... overrides) {
		Map<String, Object> r = new LinkedHashMap<>();
		r.put("name", name);
		r.put("description", "Build and support Java services");
		r.put("openings", 5);
		r.put("minExperienceMonths", 0);
		r.put("minPct", 60);
		r.put("degrees", List.of("BTECH", "BE", "MCA"));
		r.put("branches", List.of());
		r.put("batchYears", List.of());
		r.put("requiredSkills", List.of("JAVA", "SQL"));
		r.put("preferredSkills", List.of("SPRING"));
		for (int i = 0; i < overrides.length; i += 2) {
			r.put((String) overrides[i], overrides[i + 1]);
		}
		return r;
	}

	/** A valid drive 10 days ahead with two roles; overrides replace top-level fields. */
	public static Map<String, Object> drive(Object... overrides) {
		Map<String, Object> d = new LinkedHashMap<>();
		d.put("title", "Wipro walk-in drive for freshers");
		d.put("description", "Walk-in for Java developer and support roles. Bring your CV and ID.");
		d.put("venueName", "Wipro Electronic City Campus");
		d.put("venueAddress", "Doddakannelli, Sarjapur Road");
		d.put("venueCity", "BENGALURU");
		d.put("date", LocalDate.now(ZoneId.of("Asia/Kolkata")).plusDays(10).toString());
		d.put("startTime", "10:00");
		d.put("reportingTime", "09:00");
		d.put("enrollmentCap", 100);
		d.put("approvalMode", "AUTO");
		d.put("roles", new ArrayList<>(List.of(role("Java Developer"), role("Technical Support", "requiredSkills",
				List.of("ENGLISH_COMMUNICATION"), "preferredSkills", List.of(), "minPct", null, "degrees", List.of()))));
		d.put("faqs", List.of(Map.of("question", "What should I bring?", "answer", "Two copies of your CV and an ID.")));
		for (int i = 0; i < overrides.length; i += 2) {
			d.put((String) overrides[i], overrides[i + 1]);
		}
		return d;
	}

	/** Creates and publishes a drive; returns its JSON. */
	public String openDrive(String recruiter, Object... overrides) throws Exception {
		String id = Api.read(Api.body(api.post("/api/v1/recruiter/drives", recruiter, json(drive(overrides)))
			.andExpect(status().isCreated())), "$.id");
		return Api.body(api.post("/api/v1/recruiter/drives/" + id + "/publish", recruiter, null)
			.andExpect(status().isOk()));
	}

}
