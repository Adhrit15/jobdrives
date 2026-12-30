package com.jobdrive.drive;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.simple.JdbcClient;

import com.jobdrive.enrollment.EnrollmentService;
import com.jobdrive.slot.SlotService;
import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/** Job openings (D-84): post, apply, chat, move forward or decline, close on the date. */
class JobIntegrationTest extends IntegrationTest {

	private static final String JOBS = "/api/v1/recruiter/jobs";

	@Autowired
	JdbcClient jdbc;

	@Autowired
	DriveService driveService;

	@Autowired
	EnrollmentService enrollmentService;

	@Autowired
	SlotService slotService;

	Api api;
	Fixtures fx;
	String recruiter;

	@BeforeEach
	void setUp() throws Exception {
		api = new Api(mvc);
		fx = new Fixtures(this);
		recruiter = fx.recruiter();
	}

	static LocalDate day(int ahead) {
		return LocalDate.now(ZoneId.of("Asia/Kolkata")).plusDays(ahead);
	}

	static Map<String, Object> job(Object... overrides) {
		Map<String, Object> j = new LinkedHashMap<>();
		j.put("title", "Backend Developer");
		j.put("description", "Build Java services with a small team.");
		j.put("employmentType", "FULL_TIME");
		j.put("workMode", "HYBRID");
		j.put("city", "BENGALURU");
		j.put("salary", "6 to 9 LPA");
		j.put("closesOn", day(30).toString());
		j.put("openings", 2);
		j.put("requiredSkills", List.of("JAVA", "SQL"));
		j.put("preferredSkills", List.of("SPRING"));
		for (int i = 0; i < overrides.length; i += 2) {
			j.put((String) overrides[i], overrides[i + 1]);
		}
		return j;
	}

	private String openJob(Object... overrides) throws Exception {
		String id = Api.read(Api.body(api.post(JOBS, recruiter, Fixtures.json(job(overrides)))
			.andExpect(status().isCreated())), "$.id");
		return Api.body(api.post("/api/v1/recruiter/drives/" + id + "/publish", recruiter, null).andExpect(status().isOk()));
	}

	private String apply(String seeker, String job) throws Exception {
		return Api.read(Api.body(api.post("/api/v1/seeker/drives/" + Api.read(job, "$.id") + "/enroll", seeker,
				Fixtures.json(Map.of("roleId", (Object) Api.read(job, "$.roles[0].id"))))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.myEnrollment.status").value("PENDING"))
			.andExpect(jsonPath("$.myEnrollment.slot").isEmpty())), "$.myEnrollment.id");
	}

	@Test
	void aJobIsPostedAppliedToAndTalkedAbout() throws Exception {
		String job = openJob();
		String id = Api.read(job, "$.id");
		assertThat(Api.<String>read(job, "$.kind")).isEqualTo("JOB");
		assertThat(Api.<String>read(job, "$.roles[0].name")).isEqualTo("Backend Developer");
		assertThat(Api.<String>read(job, "$.date")).isEqualTo(day(30).toString());

		String seeker = fx.seekerWithCv();
		String application = apply(seeker, job);
		api.post("/api/v1/seeker/enrollments/" + application + "/messages", seeker, "{\"body\":\"Is this role remote?\"}")
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.job").value(true));
		api.post("/api/v1/recruiter/enrollments/" + application + "/messages", recruiter, "{\"body\":\"Two days at home.\"}")
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.messages.length()").value(2));

		// The person who posted it hears about the application and the message.
		String inbox = Api.body(api.get("/api/v1/notifications", recruiter).andExpect(status().isOk()));
		assertThat(Api.<List<String>>read(inbox, "$.items[*].kind")).contains("NEW_APPLICATION", "THREAD_MESSAGE");

		// The CV is stored for the company: it opens from the roster and is in the CV bank.
		api.get("/api/v1/recruiter/enrollments/" + application + "/cv-url", recruiter).andExpect(status().isOk());
		api.get("/api/v1/recruiter/cv-bank?q=spring", recruiter)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.total").value(1))
			.andExpect(jsonPath("$.candidates[0].driveTitle").value("Backend Developer"));

		// Only one application each, and jobs have no waitlist, check-in or results.
		String role = Fixtures.json(Map.of("roleId", (Object) Api.read(job, "$.roles[0].id")));
		api.post("/api/v1/seeker/drives/" + id + "/enroll", seeker, role)
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("ALREADY_ENROLLED"));
		api.post("/api/v1/seeker/drives/" + id + "/waitlist", fx.seekerWithCv(), role).andExpect(status().isConflict());
		api.put("/api/v1/recruiter/enrollments/" + application + "/check-in", recruiter, "{\"arrived\":true}")
			.andExpect(status().isConflict());
		api.post("/api/v1/recruiter/drives/" + id + "/results/publish", recruiter, null).andExpect(status().isConflict());
		slotService.backfill();
		api.get("/api/v1/recruiter/drives/" + id + "/slots", recruiter)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.length()").value(0));
	}

	@Test
	void anApplicationMovesForwardOrIsDeclinedForGood() throws Exception {
		String job = openJob();
		String seeker = fx.seekerWithCv();
		String application = apply(seeker, job);
		api.post("/api/v1/recruiter/enrollments/" + application + "/approve", recruiter, null)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("CONFIRMED"))
			.andExpect(jsonPath("$.reconfirmed").value(false));
		api.post("/api/v1/recruiter/enrollments/" + application + "/reject", recruiter, null)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("REJECTED"));
		String inbox = Api.body(api.get("/api/v1/notifications", seeker).andExpect(status().isOk()));
		assertThat(Api.<List<String>>read(inbox, "$.items[*].kind")).contains("APPLICATION_SENT", "APPLICATION_FORWARD",
				"APPLICATION_DECLINED");
		api.post("/api/v1/seeker/drives/" + Api.read(job, "$.id") + "/enroll", seeker,
				Fixtures.json(Map.of("roleId", (Object) Api.read(job, "$.roles[0].id")))).andExpect(status().isConflict());
	}

	@Test
	void aJobClosesOnItsDateAndALaterDateOpensItAgain() throws Exception {
		String job = openJob("closesOn", day(1).toString());
		String id = Api.read(job, "$.id");
		String application = apply(fx.seekerWithCv(), job);

		// The day before a drive, places are reconfirmed; a job never asks.
		enrollmentService.runReconfirmation();
		api.get("/api/v1/recruiter/drives/" + id + "/enrollments", recruiter)
			.andExpect(jsonPath("$.enrollees[0].reconfirmationRequested").value(false));

		jdbc.sql("""
				update drives set starts_at = now() - interval '1 minute', reporting_at = now() - interval '1 minute',
				       ends_at = now() - interval '1 minute' where id = cast(:id as uuid)
				""").param("id", id).update();
		driveService.closeAtCutoff();
		api.get("/api/v1/recruiter/drives/" + id, recruiter)
			.andExpect(jsonPath("$.status").value("CLOSED"))
			.andExpect(jsonPath("$.closeReason").value("CUTOFF"));
		api.post("/api/v1/recruiter/drives/" + id + "/reopen", recruiter, null).andExpect(status().isConflict());
		// Applicants are still there to work with.
		api.post("/api/v1/recruiter/enrollments/" + application + "/approve", recruiter, null).andExpect(status().isOk());

		api.put(JOBS + "/" + id, recruiter,
				Fixtures.json(job("closesOn", day(20).toString(), "title", "Senior Backend Developer", "openings", 4)))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("OPEN"))
			.andExpect(jsonPath("$.roles[0].name").value("Senior Backend Developer"))
			.andExpect(jsonPath("$.roles[0].openings").value(4))
			.andExpect(jsonPath("$.activeCount").value(1));
		api.put(JOBS + "/" + id, recruiter, Fixtures.json(job("requiredSkills", List.of("PYTHON"))))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("ROLES_LOCKED"));
	}

	@Test
	void visitorsBrowseJobsAndDrivesTogetherOrApart() throws Exception {
		String word = "Zeta" + System.nanoTime();
		String job = openJob("title", word + " job", "workMode", "REMOTE", "city", null);
		fx.openDrive(recruiter, "title", word + " drive");
		String url = "/api/v1/public/drives?q=" + word;
		// Apps from before jobs existed send no kind and keep getting drives only.
		api.get(url, null).andExpect(jsonPath("$.length()").value(1)).andExpect(jsonPath("$[0].kind").value("DRIVE"));
		api.get(url + "&kind=ALL", null).andExpect(jsonPath("$.length()").value(2));
		// A remote job shows for any city.
		api.get(url + "&kind=JOB&city=PUNE", null)
			.andExpect(jsonPath("$.length()").value(1))
			.andExpect(jsonPath("$[0].venueCityName").value("Remote"));
		api.get("/d/" + Api.read(job, "$.id"), null)
			.andExpect(status().isOk())
			.andExpect(content().string(org.hamcrest.Matchers.containsString("Full-time job, remote. 6 to 9 LPA. Apply by")));
		String seeker = fx.seekerWithCv();
		api.get("/api/v1/seeker/drives?role=" + word + "&kind=JOB", seeker)
			.andExpect(jsonPath("$.drives.length()").value(1))
			.andExpect(jsonPath("$.drives[0].bestScore").isNumber());
		api.get("/api/v1/seeker/drives?role=" + word, seeker).andExpect(jsonPath("$.drives.length()").value(1));
	}

	@Test
	void mistakesAreExplainedAndOtherCompaniesSeeNothing() throws Exception {
		api.post(JOBS, recruiter, Fixtures.json(job("city", null, "requiredSkills", List.of(), "closesOn", day(-1).toString())))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.errors.city").exists())
			.andExpect(jsonPath("$.errors.closesOn").exists())
			.andExpect(jsonPath("$.errors.requiredSkills").exists());
		String id = Api.read(openJob(), "$.id");
		String other = fx.recruiter();
		api.put(JOBS + "/" + id, other, Fixtures.json(job())).andExpect(status().isNotFound());
		api.get("/api/v1/recruiter/drives/" + id + "/enrollments", other).andExpect(status().isNotFound());
		// A job isn't edited as a drive, nor a drive as a job.
		api.put("/api/v1/recruiter/drives/" + id, recruiter, Fixtures.json(Fixtures.drive())).andExpect(status().isNotFound());
		String drive = Api.read(fx.openDrive(recruiter), "$.id");
		api.put(JOBS + "/" + drive, recruiter, Fixtures.json(job())).andExpect(status().isNotFound());
		api.post(JOBS, fx.seekerWithCv(), Fixtures.json(job())).andExpect(status().isForbidden());
	}

	@Test
	void pausingACompanyHidesItsPostingsAndStopsNewApplications() throws Exception {
		String admin = fx.admin();
		String company = fx.company(admin);
		recruiter = fx.recruiter(admin, company);
		String word = "Yota" + System.nanoTime();
		String job = openJob("title", word);
		String id = Api.read(job, "$.id");
		String seeker = fx.seekerWithCv();
		String list = "/api/v1/public/drives?kind=ALL&q=" + word;
		api.get(list, null).andExpect(jsonPath("$.length()").value(1));

		api.patch("/api/v1/admin/companies/" + company, admin, "{\"active\":false}").andExpect(status().isOk());
		api.get(list, null).andExpect(jsonPath("$.length()").value(0));
		api.get("/api/v1/public/drives/" + id, null).andExpect(status().isNotFound());
		api.get("/d/" + id, null).andExpect(status().isNotFound());
		api.post("/api/v1/seeker/drives/" + id + "/enroll", seeker,
				Fixtures.json(Map.of("roleId", (Object) Api.read(job, "$.roles[0].id")))).andExpect(status().isConflict());

		api.patch("/api/v1/admin/companies/" + company, admin, "{\"active\":true}").andExpect(status().isOk());
		api.get(list, null).andExpect(jsonPath("$.length()").value(1));
	}

}
