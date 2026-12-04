package com.jobdrive.drive;

import static com.jobdrive.support.Fixtures.drive;
import static com.jobdrive.support.Fixtures.json;
import static com.jobdrive.support.Fixtures.role;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

class DriveIntegrationTest extends IntegrationTest {

	static final String DRIVES = "/api/v1/recruiter/drives";

	Api api;
	Fixtures fx;
	String recruiter;

	@BeforeEach
	void setUp() throws Exception {
		api = new Api(mvc);
		fx = new Fixtures(this);
		recruiter = fx.recruiter();
	}

	String create(Object... overrides) throws Exception {
		return Api.read(Api.body(api.post(DRIVES, recruiter, json(drive(overrides))).andExpect(status().isCreated())),
				"$.id");
	}

	@Test
	void aRecruiterCreatesADriveWithTwoRolesCapsEligibilityAndFaqs() throws Exception {
		String id = create();
		api.get(DRIVES + "/" + id, recruiter)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("DRAFT"))
			.andExpect(jsonPath("$.enrollmentCap").value(100))
			.andExpect(jsonPath("$.slotsLeft").value(100))
			.andExpect(jsonPath("$.startTime").value("10:00:00"))
			.andExpect(jsonPath("$.reportingTime").value("09:00:00"))
			.andExpect(jsonPath("$.venueCityName").value("Bengaluru"))
			.andExpect(jsonPath("$.roles", hasSize(2)))
			.andExpect(jsonPath("$.roles[0].name").value("Java Developer"))
			.andExpect(jsonPath("$.roles[0].minPct").value(60))
			.andExpect(jsonPath("$.roles[0].degrees[*].code").value(org.hamcrest.Matchers.contains("BE", "BTECH", "MCA")))
			.andExpect(jsonPath("$.roles[0].requiredSkills[*].name").value(org.hamcrest.Matchers.contains("Java", "SQL")))
			.andExpect(jsonPath("$.roles[1].name").value("Technical Support"))
			.andExpect(jsonPath("$.faqs[0].question").value("What should I bring?"));
		api.get(DRIVES, recruiter).andExpect(jsonPath("$[0].id").value(id));
	}

	@Test
	void publishCloseAndReopen() throws Exception {
		String id = create();
		api.post(DRIVES + "/" + id + "/publish", null, null).andExpect(status().isUnauthorized());
		api.post(DRIVES + "/" + id + "/publish", recruiter, null).andExpect(jsonPath("$.status").value("OPEN"));
		api.post(DRIVES + "/" + id + "/publish", recruiter, null).andExpect(jsonPath("$.code").value("DRIVE_NOT_DRAFT"));
		api.post(DRIVES + "/" + id + "/close", recruiter, null)
			.andExpect(jsonPath("$.status").value("CLOSED"))
			.andExpect(jsonPath("$.closeReason").value("MANUAL"));
		api.post(DRIVES + "/" + id + "/reopen", recruiter, null).andExpect(jsonPath("$.status").value("OPEN"));
		api.delete(DRIVES + "/" + id, recruiter).andExpect(jsonPath("$.code").value("DRIVE_NOT_DRAFT"));
	}

	@Test
	void validationNamesEachBadField() throws Exception {
		var d = drive("reportingTime", "11:00", "venueCity", "ATLANTIS", "enrollmentCap", 3, "roles",
				List.of(role("Dev", "requiredSkills", List.of("COBOL_9000"), "degrees", List.of("PHD_X")),
						role("Dev", "preferredSkills", List.of("JAVA"))));
		api.post(DRIVES, recruiter, json(d))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.errors.reportingTime").exists())
			.andExpect(jsonPath("$.errors.venueCity").exists())
			.andExpect(jsonPath("$.errors.enrollmentCap").exists())
			.andExpect(jsonPath("$.errors['roles[0].requiredSkills']").exists())
			.andExpect(jsonPath("$.errors['roles[0].degrees']").exists())
			.andExpect(jsonPath("$.errors['roles[1].name']").exists())
			.andExpect(jsonPath("$.errors['roles[1].preferredSkills']").exists());

		api.post(DRIVES, recruiter, json(drive("roles", List.of(), "title", " ")))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.errors.roles").exists())
			.andExpect(jsonPath("$.errors.title").exists());

		String past = LocalDate.now(ZoneId.of("Asia/Kolkata")).minusDays(1).toString();
		api.post(DRIVES, recruiter, json(drive("date", past))).andExpect(jsonPath("$.errors.date").exists());
	}

	@Test
	void rolesLockOncePublishedButDetailsCanChange() throws Exception {
		String id = create();
		api.post(DRIVES + "/" + id + "/publish", recruiter, null).andExpect(status().isOk());
		api.put(DRIVES + "/" + id, recruiter, json(drive("title", "Updated title", "enrollmentCap", 150)))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.title").value("Updated title"))
			.andExpect(jsonPath("$.enrollmentCap").value(150));
		api.put(DRIVES + "/" + id, recruiter, json(drive("roles", List.of(role("Only one role")))))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("ROLES_LOCKED"));
	}

	@Test
	void otherCompaniesAndSeekersCantSeeTheDrive() throws Exception {
		String id = create();
		String other = fx.recruiter();
		api.get(DRIVES + "/" + id, other).andExpect(status().isNotFound());
		api.post(DRIVES + "/" + id + "/publish", other, null).andExpect(status().isNotFound());
		String seeker = fx.seeker();
		api.get(DRIVES, seeker).andExpect(status().isForbidden());
	}

	@Test
	void draftsCanBeDeleted() throws Exception {
		String id = create();
		api.delete(DRIVES + "/" + id, recruiter).andExpect(status().isNoContent());
		api.get(DRIVES + "/" + id, recruiter).andExpect(status().isNotFound());
	}

}
