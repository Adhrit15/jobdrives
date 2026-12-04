package com.jobdrive.drive;

import static com.jobdrive.support.Fixtures.role;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;
import static org.hamcrest.Matchers.nullValue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockMultipartFile;

import com.jobdrive.cv.CvIntegrationTest;
import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

class SeekerBrowseIntegrationTest extends IntegrationTest {

	Api api;
	Fixtures fx;
	String recruiter;

	@BeforeEach
	void setUp() throws Exception {
		api = new Api(mvc);
		fx = new Fixtures(this);
		recruiter = fx.recruiter();
	}

	void uploadCv(String token, String... lines) throws Exception {
		mvc.perform(multipart("/api/v1/seeker/cv")
			.file(new MockMultipartFile("file", "cv.pdf", "application/pdf", CvIntegrationTest.pdf(lines)))
			.param("consent", "true")
			.header("Authorization", "Bearer " + token)).andExpect(status().isOk());
	}

	@Test
	void withoutACvDrivesShowWithoutScores() throws Exception {
		String title = "NoCv drive " + System.nanoTime();
		String id = Api.read(fx.openDrive(recruiter, "title", title), "$.id");
		String seeker = fx.seeker();
		api.get("/api/v1/seeker/drives?role=" + title, seeker)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.hasCv").value(false))
			.andExpect(jsonPath("$.drives[0].drive.id").value(id))
			.andExpect(jsonPath("$.drives[0].drive.slotsLeft").value(100))
			.andExpect(jsonPath("$.drives[0].bestScore").value(nullValue()))
			.andExpect(jsonPath("$.drives[0].fits[0].match").value(nullValue()));
	}

	@Test
	void withACvRolesAreScoredAndSorted() throws Exception {
		String tag = "Scored" + System.nanoTime();
		String weak = Api.read(fx.openDrive(recruiter, "title", tag + " weak", "roles",
				List.of(role("Python Developer", "requiredSkills", List.of("PYTHON", "DJANGO"), "preferredSkills", List.of()))), "$.id");
		String strong = Api.read(fx.openDrive(recruiter, "title", tag + " strong"), "$.id");
		String seeker = fx.seeker();
		uploadCv(seeker, "Skills: Core Java, SQL, Spring Boot", "Built Java services");

		api.get("/api/v1/seeker/drives?role=" + tag, seeker)
			.andExpect(jsonPath("$.hasCv").value(true))
			.andExpect(jsonPath("$.drives[*].drive.id").value(contains(strong, weak)))
			.andExpect(jsonPath("$.drives[0].fits[0].match.requiredPct").value(100))
			.andExpect(jsonPath("$.drives[0].fits[0].match.matchedSkills[*].code").value(hasItem("SPRING")))
			.andExpect(jsonPath("$.drives[1].fits[0].match.missingRequired[*].code").value(contains("DJANGO", "PYTHON")));

		api.get("/api/v1/seeker/drives?sort=date&role=" + tag, seeker).andExpect(jsonPath("$.drives.length()").value(2));
	}

	@Test
	void ineligibleRolesExplainWhyAndCanBeHidden() throws Exception {
		String tag = "Elig" + System.nanoTime();
		fx.openDrive(recruiter, "title", tag, "roles", List.of(role("Analyst", "minPct", 80)));
		String seeker = fx.seeker("aggregatePct", 65);
		api.get("/api/v1/seeker/drives?role=" + tag, seeker)
			.andExpect(jsonPath("$.drives[0].eligibleForAny").value(false))
			.andExpect(jsonPath("$.drives[0].fits[0].reasons[0]").value("This role needs at least 80% aggregate. You have 65%."));
		api.get("/api/v1/seeker/drives?eligibleOnly=true&role=" + tag, seeker).andExpect(jsonPath("$.drives.length()").value(0));
	}

	@Test
	void draftsAndFiltersAreRespected() throws Exception {
		String tag = "Filter" + System.nanoTime();
		String draft = Api.read(Api.body(api.post("/api/v1/recruiter/drives", recruiter,
				Fixtures.json(Fixtures.drive("title", tag + " draft")))), "$.id");
		fx.openDrive(recruiter, "title", tag + " pune", "venueCity", "PUNE");
		String seeker = fx.seeker();
		api.get("/api/v1/seeker/drives?role=" + tag, seeker)
			.andExpect(jsonPath("$.drives[*].drive.id").value(not(hasItem(draft))));
		api.get("/api/v1/seeker/drives?city=BENGALURU&role=" + tag, seeker).andExpect(jsonPath("$.drives.length()").value(0));
		api.get("/api/v1/seeker/drives/" + draft, seeker).andExpect(status().isNotFound());
	}

}
