package com.jobdrive.enrollment;

import static com.jobdrive.support.Fixtures.json;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import com.jobdrive.gdrive.DriveConnectorService;
import com.jobdrive.support.Api;
import com.jobdrive.support.AuthTestConfig.FakeGoogleDrive;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/**
 * Drive day and after (D-73 to D-76, D-78): tokens and check-in, assessment, published results,
 * the CSV export, the public share link, the CV bank and the Google Drive copy of CVs.
 */
class DriveDayIntegrationTest extends IntegrationTest {

	@Autowired
	FakeGoogleDrive googleDrive;

	@Autowired
	DriveConnectorService connector;

	Api api;
	Fixtures fx;
	String recruiter;

	@BeforeEach
	void setUp() throws Exception {
		api = new Api(mvc);
		fx = new Fixtures(this);
		recruiter = fx.recruiter();
	}

	record Drive(String id, String role) {
	}

	Drive open(Object... overrides) throws Exception {
		String json = fx.openDrive(recruiter, overrides);
		return new Drive(Api.read(json, "$.id"), Api.read(json, "$.roles[0].id"));
	}

	String[] enroll(Drive d) throws Exception {
		String seeker = fx.seekerWithCv();
		String body = Api.body(api.post("/api/v1/seeker/drives/" + d.id() + "/enroll", seeker,
				json(Map.of("roleId", d.role()))).andExpect(status().isOk()));
		return new String[] { seeker, Api.read(body, "$.myEnrollment.id") };
	}

	@Test
	void tokensCheckInAssessmentAndPublishedResults() throws Exception {
		Drive d = open("whatToBring", "Two copies of your CV and a photo ID", "selectionProcess",
				"Aptitude test, then a technical interview", "contactNote", "Ask for Priya at reception",
				"mapUrl", "https://maps.example/wipro");
		String[] a = enroll(d);
		String[] b = enroll(d);
		api.get("/api/v1/seeker/drives/" + d.id(), a[0])
			.andExpect(jsonPath("$.myEnrollment.tokenNo").value(1))
			.andExpect(jsonPath("$.drive.whatToBring").value("Two copies of your CV and a photo ID"))
			.andExpect(jsonPath("$.drive.mapUrl").value("https://maps.example/wipro"));

		// The desk finds token 2 and checks them in.
		api.get("/api/v1/recruiter/drives/" + d.id() + "/tokens/2", recruiter)
			.andExpect(jsonPath("$.id").value(b[1]));
		api.put("/api/v1/recruiter/enrollments/" + b[1] + "/check-in", recruiter, json(Map.of("arrived", true)))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.day.checkedInAt").exists());
		api.get("/api/v1/seeker/enrollments", b[0]).andExpect(jsonPath("$[0].checkedIn").value(true));

		api.patch("/api/v1/recruiter/enrollments/" + b[1] + "/assessment", recruiter,
				json(Map.of("rating", 5, "panelNote", "Strong on SQL", "outcome", "SELECTED", "outcomeNote", "Offer in a week")))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.day.outcome").value("SELECTED"))
			.andExpect(jsonPath("$.day.rating").value(5));
		api.patch("/api/v1/recruiter/enrollments/" + a[1] + "/assessment", recruiter,
				json(Map.of("outcome", "NOT_SELECTED")));
		api.patch("/api/v1/recruiter/enrollments/" + a[1] + "/assessment", recruiter, json(Map.of("rating", 9)))
			.andExpect(status().isBadRequest());

		// Not published yet: the candidate can't see it.
		api.get("/api/v1/seeker/enrollments", b[0]).andExpect(jsonPath("$[0].result").doesNotExist());

		api.post("/api/v1/recruiter/drives/" + d.id() + "/results/publish", recruiter, null)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.publishedAt").exists())
			.andExpect(jsonPath("$.roles[0].selected").value(1))
			.andExpect(jsonPath("$.roles[0].notSelected").value(1))
			.andExpect(jsonPath("$.roles[0].checkedIn").value(1))
			.andExpect(jsonPath("$.selected[0].tokenNo").value(2));
		api.get("/api/v1/seeker/enrollments", b[0])
			.andExpect(jsonPath("$[0].result").value("SELECTED"))
			.andExpect(jsonPath("$[0].resultNote").value("Offer in a week"));
		api.get("/api/v1/notifications", b[0]).andExpect(jsonPath("$.items[0].kind").value("RESULT_SELECTED"));
		api.get("/api/v1/notifications", a[0]).andExpect(jsonPath("$.items[0].kind").value("RESULT_NOT_SELECTED"));

		// After publishing, a changed outcome reaches the candidate straight away.
		api.patch("/api/v1/recruiter/enrollments/" + a[1] + "/assessment", recruiter, json(Map.of("outcome", "ON_HOLD")));
		api.get("/api/v1/notifications", a[0]).andExpect(jsonPath("$.items[0].kind").value("RESULT_ON_HOLD"));

		String csv = Api.body(api.get("/api/v1/recruiter/drives/" + d.id() + "/export.csv", recruiter)
			.andExpect(status().isOk())
			.andExpect(content().contentTypeCompatibleWith("text/csv")));
		assertThat(csv).contains("\"Token\",\"Name\"").contains("\"SELECTED\"").contains("Strong on SQL");
		assertThat(csv.lines().count()).isEqualTo(3);

		// Another company sees nothing.
		api.get("/api/v1/recruiter/drives/" + d.id() + "/results", fx.recruiter()).andExpect(status().isNotFound());
	}

	@Test
	void anyoneCanOpenAPublishedDriveFromItsShareLink() throws Exception {
		Drive d = open("title", "Java walk-in <Bengaluru>");
		api.get("/api/v1/public/drives/" + d.id(), null)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.title").value("Java walk-in <Bengaluru>"));
		String html = Api.body(api.get("/d/" + d.id(), null).andExpect(status().isOk()));
		assertThat(html).contains("og:title").contains("Java walk-in &lt;Bengaluru&gt;").contains("/#/drive/" + d.id())
			.contains("Built by BhaskyITSolutions").doesNotContain("<Bengaluru>");

		String draft = Api.read(Api.body(api.post("/api/v1/recruiter/drives", recruiter, json(Fixtures.drive()))), "$.id");
		api.get("/api/v1/public/drives/" + draft, null).andExpect(status().isNotFound());
		api.get("/d/" + draft, null).andExpect(status().isNotFound());
		api.get("/d/not-a-uuid", null).andExpect(status().isNotFound());
	}

	@Test
	void anyoneCanBrowseOpenDrivesWithoutSigningIn() throws Exception {
		Drive d = open("title", "Java walk-in");
		String draft = Api.read(Api.body(api.post("/api/v1/recruiter/drives", recruiter, json(Fixtures.drive()))), "$.id");

		String all = Api.body(api.get("/api/v1/public/drives", null).andExpect(status().isOk()));
		List<String> ids = Api.read(all, "$[*].id");
		assertThat(ids).contains(d.id().toString()).doesNotContain(draft);

		List<String> found = Api.read(Api.body(api.get("/api/v1/public/drives?q=JAVA", null)), "$[*].id");
		assertThat(found).contains(d.id().toString());
		List<String> none = Api.read(Api.body(api.get("/api/v1/public/drives?q=no-such-role", null)), "$[*].id");
		assertThat(none).isEmpty();

		// Enrolling still needs an account.
		api.post("/api/v1/seeker/drives/" + d.id() + "/enroll", null, "{}").andExpect(status().isUnauthorized());
	}

	@Test
	void theCvBankFindsApplicantsByWhatTheirCvSays() throws Exception {
		Drive d = open();
		enroll(d);
		String bank = Api.body(api.get("/api/v1/recruiter/cv-bank?q=spring", recruiter).andExpect(status().isOk()));
		assertThat((Integer) Api.read(bank, "$.total")).isEqualTo(1);
		assertThat((String) Api.read(bank, "$.candidates[0].snippet")).containsIgnoringCase("«spring»");
		assertThat((List<String>) Api.read(bank, "$.candidates[0].skills")).isNotEmpty();
		api.get("/api/v1/recruiter/cv-bank?q=cobol", recruiter).andExpect(jsonPath("$.total").value(0));
		api.get("/api/v1/recruiter/cv-bank", recruiter).andExpect(jsonPath("$.candidates.length()").value(1));
		// Only the company's own applicants.
		api.get("/api/v1/recruiter/cv-bank?q=spring", fx.recruiter()).andExpect(jsonPath("$.total").value(0));
	}

	@Test
	void aConnectedGoogleDriveGetsACopyOfEveryCv() throws Exception {
		// Fixtures' recruiters aren't company admins; use the platform owner's company.
		String admin = fx.admin();
		String json = fx.openDrive(admin);
		Drive d = new Drive(Api.read(json, "$.id"), Api.read(json, "$.roles[0].id"));
		String[] early = enroll(d);

		String url = Api.read(Api.body(api.post("/api/v1/company/google-drive/connect", admin, null)
			.andExpect(status().isOk())), "$.url");
		String state = url.replaceAll(".*state=([^&]+).*", "$1");
		String location = api.get("/api/v1/integrations/google-drive/callback?code=abc&state=" + state, null)
			.andExpect(status().isFound()).andReturn().getResponse().getHeader("Location");
		assertThat(location).endsWith("/#/recruiter/company?drive=connected");
		api.get("/api/v1/company/google-drive", admin)
			.andExpect(jsonPath("$.connected").value(true))
			.andExpect(jsonPath("$.account").value("hr@company.test"))
			.andExpect(jsonPath("$.folderUrl").value("https://drive.test/folder-1"));

		// A tampered state is refused.
		assertThat(api.get("/api/v1/integrations/google-drive/callback?code=abc&state=" + state + "x", null)
			.andReturn().getResponse().getHeader("Location")).endsWith("drive=expired");

		enroll(d);
		api.post("/api/v1/company/google-drive/copy-earlier", admin, null).andExpect(status().isOk());
		int before = googleDrive.uploads.size();
		connector.exportDue();
		assertThat(googleDrive.uploads.size() - before).isEqualTo(2);
		assertThat(googleDrive.uploads.getLast()).startsWith("folder-1/Ravi Kumar - ");
		api.get("/api/v1/company/google-drive", admin).andExpect(jsonPath("$.copied").value(2));
		assertThat(early).hasSize(2);

		// Ordinary recruiters can't connect or disconnect.
		api.post("/api/v1/company/google-drive/connect", recruiter, null).andExpect(status().isForbidden());
		api.post("/api/v1/company/google-drive/disconnect", admin, null)
			.andExpect(jsonPath("$.connected").value(false));
	}

}
