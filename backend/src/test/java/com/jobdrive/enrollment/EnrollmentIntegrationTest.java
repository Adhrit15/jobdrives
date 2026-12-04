package com.jobdrive.enrollment;

import static com.jobdrive.support.Fixtures.json;
import static com.jobdrive.support.Fixtures.role;
import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.startsWith;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

class EnrollmentIntegrationTest extends IntegrationTest {

	@Autowired
	JdbcTemplate jdbc;

	@Autowired
	EnrollmentService service;

	Api api;
	Fixtures fx;
	String recruiter;

	@BeforeEach
	void setUp() throws Exception {
		api = new Api(mvc);
		fx = new Fixtures(this);
		recruiter = fx.recruiter();
	}

	record Drive(String id, String javaRole, String supportRole) {
	}

	Drive open(Object... overrides) throws Exception {
		String json = fx.openDrive(recruiter, overrides);
		return new Drive(Api.read(json, "$.id"), Api.read(json, "$.roles[0].id"), Api.read(json, "$.roles[1].id"));
	}

	org.springframework.test.web.servlet.ResultActions enroll(String seeker, Drive d, String role) throws Exception {
		return api.post("/api/v1/seeker/drives/" + d.id() + "/enroll", seeker, json(Map.of("roleId", role)));
	}

	String enrollmentId(String seeker, Drive d, String role) throws Exception {
		var r = enroll(seeker, d, role);
		org.assertj.core.api.Assertions.assertThat(r.andReturn().getResponse().getStatus())
			.as(r.andReturn().getResponse().getContentAsString()).isEqualTo(200);
		return Api.read(Api.body(r), "$.myEnrollment.id");
	}

	String driveStatus(Drive d) throws Exception {
		return Api.read(Api.body(api.get("/api/v1/recruiter/drives/" + d.id(), recruiter)), "$.status");
	}

	@Test
	void aSeekerEnrollsAndTheRecruiterSeesThem() throws Exception {
		Drive d = open();
		String seeker = fx.seekerWithCv();
		enroll(seeker, d, d.javaRole())
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.myEnrollment.status").value("CONFIRMED"))
			.andExpect(jsonPath("$.drive.slotsLeft").value(99));

		api.get("/api/v1/recruiter/drives/" + d.id() + "/enrollments", recruiter)
			.andExpect(jsonPath("$.counts.CONFIRMED").value(1))
			.andExpect(jsonPath("$.enrollees[0].seeker.name").value("Ravi Kumar"))
			.andExpect(jsonPath("$.enrollees[0].seeker.degree").value("B.Tech"))
			.andExpect(jsonPath("$.enrollees[0].seeker.skills[*].code").value(org.hamcrest.Matchers.hasItem("JAVA")))
			.andExpect(jsonPath("$.enrollees[0].matchScore").isNumber())
			.andExpect(jsonPath("$.enrollees[0].roleName").value("Java Developer"));

		String enrollment = Api.read(Api.body(api.get("/api/v1/seeker/enrollments", seeker)), "$[0].id");
		api.get("/api/v1/recruiter/enrollments/" + enrollment + "/cv-url", recruiter)
			.andExpect(jsonPath("$.url").value(startsWith("https://storage.test/cvs/")));
		api.get("/api/v1/recruiter/enrollments/" + enrollment + "/cv-url", fx.recruiter())
			.andExpect(status().isNotFound());
		assertThat(jdbc.queryForObject("select count(*) from audit_log where action = 'CV_VIEWED' and entity_id = ?",
				Integer.class, enrollment)).isEqualTo(1);
	}

	@Test
	void enrollingNeedsACvEligibilityAndOnePlacePerDrive() throws Exception {
		Drive d = open("roles", List.of(role("Java Developer", "minPct", 70), role("Support")));
		api.post("/api/v1/seeker/drives/" + d.id() + "/enroll", fx.seeker(), json(Map.of("roleId", d.javaRole())))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("CV_REQUIRED"));

		String low = fx.seekerWithCv("aggregatePct", 65);
		enroll(low, d, d.javaRole())
			.andExpect(status().isUnprocessableContent())
			.andExpect(jsonPath("$.code").value("NOT_ELIGIBLE"))
			.andExpect(jsonPath("$.reasons[0]").value("This role needs at least 70% aggregate. You have 65%."));

		enroll(low, d, d.supportRole()).andExpect(status().isOk());
		enroll(low, d, d.supportRole()).andExpect(jsonPath("$.code").value("ALREADY_ENROLLED"));
	}

	@Test
	void theDriveClosesAtTheCapAndTheWaitlistFillsFreedPlaces() throws Exception {
		Drive d = open("enrollmentCap", 10, "roles", List.of(role("Java Developer", "openings", 5), role("Support", "openings", 5)));
		jdbc.update("update drives set enrollment_cap = 2 where id = ?::uuid", d.id());
		String a = fx.seekerWithCv();
		String b = fx.seekerWithCv();
		String c = fx.seekerWithCv();
		String aId = enrollmentId(a, d, d.javaRole());
		enrollmentId(b, d, d.javaRole());
		assertThat(driveStatus(d)).isEqualTo("CLOSED");

		enroll(c, d, d.javaRole()).andExpect(jsonPath("$.code").value("DRIVE_FULL"));
		api.post("/api/v1/seeker/drives/" + d.id() + "/waitlist", c, json(Map.of("roleId", d.javaRole())))
			.andExpect(jsonPath("$.myEnrollment.status").value("WAITLISTED"))
			.andExpect(jsonPath("$.myEnrollment.waitlistPosition").value(1));

		api.post("/api/v1/seeker/enrollments/" + aId + "/withdraw", a, null).andExpect(status().isNoContent());
		api.get("/api/v1/seeker/drives/" + d.id(), c).andExpect(jsonPath("$.myEnrollment.status").value("CONFIRMED"));
		assertThat(driveStatus(d)).isEqualTo("CLOSED");

		String bId = Api.read(Api.body(api.get("/api/v1/seeker/enrollments", b)), "$[0].id");
		api.post("/api/v1/seeker/enrollments/" + bId + "/withdraw", b, null).andExpect(status().isNoContent());
		assertThat(driveStatus(d)).as("a free slot and nobody waiting reopens it").isEqualTo("OPEN");
	}

	@Nested
	class ManualApproval {

		@Test
		void pendingCountsTowardTheCapAndRejectionFreesTheSlot() throws Exception {
			Drive d = open("approvalMode", "MANUAL", "enrollmentCap", 10,
					"roles", List.of(role("Java Developer", "openings", 5), role("Support", "openings", 5)));
			jdbc.update("update drives set enrollment_cap = 1 where id = ?::uuid", d.id());
			String a = fx.seekerWithCv();
			String id = Api.read(Api.body(enroll(a, d, d.javaRole())
				.andExpect(jsonPath("$.myEnrollment.status").value("PENDING"))), "$.myEnrollment.id");
			assertThat(driveStatus(d)).isEqualTo("CLOSED");

			api.post("/api/v1/recruiter/enrollments/" + id + "/reject", recruiter, null)
				.andExpect(jsonPath("$.status").value("REJECTED"));
			assertThat(driveStatus(d)).isEqualTo("OPEN");

			String b = fx.seekerWithCv();
			String bId = enrollmentId(b, d, d.javaRole());
			api.post("/api/v1/recruiter/enrollments/" + bId + "/approve", recruiter, null)
				.andExpect(jsonPath("$.status").value("CONFIRMED"));
			api.post("/api/v1/recruiter/enrollments/" + bId + "/approve", recruiter, null)
				.andExpect(jsonPath("$.code").value("NOT_PENDING"));
		}

	}

	@Test
	void overridesAndShortlistsAreAudited() throws Exception {
		Drive d = open();
		String id = enrollmentId(fx.seekerWithCv(), d, d.javaRole());
		api.patch("/api/v1/recruiter/enrollments/" + id, recruiter, json(Map.of("scoreOverride", 90)))
			.andExpect(jsonPath("$.errors.reason").exists());
		api.patch("/api/v1/recruiter/enrollments/" + id, recruiter,
				json(Map.of("scoreOverride", 90, "reason", "Strong interview at the campus", "shortlisted", true)))
			.andExpect(jsonPath("$.scoreOverride").value(90))
			.andExpect(jsonPath("$.shortlisted").value(true));
		assertThat(jdbc.queryForObject(
				"select after->>'scoreOverride' from audit_log where action = 'ENROLLMENT_OVERRIDDEN' and entity_id = ?",
				String.class, id)).isEqualTo("90");
	}

	@Test
	void reconfirmationReleasesSilentPlacesToTheWaitlist() throws Exception {
		Drive d = open("enrollmentCap", 10, "roles", List.of(role("Java Developer", "openings", 5), role("Support", "openings", 5)));
		jdbc.update("update drives set enrollment_cap = 2 where id = ?::uuid", d.id());
		String a = fx.seekerWithCv();
		String b = fx.seekerWithCv();
		String c = fx.seekerWithCv();
		String aId = enrollmentId(a, d, d.javaRole());
		String bId = enrollmentId(b, d, d.javaRole());
		api.post("/api/v1/seeker/drives/" + d.id() + "/waitlist", c, json(Map.of("roleId", d.javaRole())));

		Instant reporting = LocalDate.now(ZoneId.of("Asia/Kolkata")).plusDays(10).atTime(9, 0)
			.atZone(ZoneId.of("Asia/Kolkata")).toInstant();
		clock.set(reporting.minus(Duration.ofHours(20)));
		service.runReconfirmation();
		api.get("/api/v1/seeker/enrollments", a).andExpect(jsonPath("$[0].reconfirmationDue").value(true));
		api.post("/api/v1/seeker/enrollments/" + aId + "/reconfirm", a, null).andExpect(status().isNoContent());

		clock.set(reporting.minus(Duration.ofHours(11)));
		service.runReconfirmation();
		assertThat(statusOf(aId)).isEqualTo("CONFIRMED");
		assertThat(statusOf(bId)).isEqualTo("WITHDRAWN");
		api.get("/api/v1/seeker/drives/" + d.id(), c).andExpect(jsonPath("$.myEnrollment.status").value("CONFIRMED"));
		api.get("/api/v1/notifications", b).andExpect(jsonPath("$.items[0].kind").value("PLACE_RELEASED"));
	}

	String statusOf(String enrollmentId) {
		return jdbc.queryForObject("select status from enrollments where id = ?::uuid", String.class, enrollmentId);
	}

	@Test
	void announcementsAndThreadsWorkEndToEnd() throws Exception {
		Drive d = open();
		String seeker = fx.seekerWithCv();
		String id = enrollmentId(seeker, d, d.javaRole());

		api.post("/api/v1/recruiter/drives/" + d.id() + "/announcements", recruiter,
				json(Map.of("body", "Report at 9:00 at Gate 2"))).andExpect(status().isCreated());
		api.get("/api/v1/seeker/drives/" + d.id() + "/announcements", seeker)
			.andExpect(jsonPath("$[0].body").value("Report at 9:00 at Gate 2"));
		api.get("/api/v1/notifications", seeker)
			.andExpect(jsonPath("$.items[0].kind").value("ANNOUNCEMENT"))
			.andExpect(jsonPath("$.unread").value(2));

		api.post("/api/v1/seeker/enrollments/" + id + "/messages", seeker, json(Map.of("body", "Is parking available?")))
			.andExpect(jsonPath("$.messages[0].mine").value(true));
		api.get("/api/v1/recruiter/drives/" + d.id() + "/enrollments", recruiter)
			.andExpect(jsonPath("$.enrollees[0].unreadMessages").value(1));
		api.post("/api/v1/recruiter/enrollments/" + id + "/messages", recruiter,
				json(Map.of("body", "Yes, two-wheeler parking at Gate 3.")))
			.andExpect(jsonPath("$.messages.length()").value(2));
		api.get("/api/v1/seeker/enrollments/" + id + "/messages", seeker)
			.andExpect(jsonPath("$.messages[1].senderRole").value("RECRUITER"))
			.andExpect(jsonPath("$.messages[1].mine").value(false));
		api.get("/api/v1/seeker/enrollments/" + id + "/messages", fx.seekerWithCv()).andExpect(status().isNotFound());
	}

	@Test
	void deletingTheAccountFreesThePlaceAndAnonymises() throws Exception {
		Drive d = open();
		String seeker = fx.seekerWithCv();
		String id = enrollmentId(seeker, d, d.javaRole());
		api.delete("/api/v1/seeker/account", seeker).andExpect(status().isNoContent());
		assertThat(statusOf(id)).isEqualTo("WITHDRAWN");
		assertThat(jdbc.queryForObject("select seeker_id from enrollments where id = ?::uuid", UUID.class, id)).isNull();
		api.get("/api/v1/recruiter/drives/" + d.id(), recruiter).andExpect(jsonPath("$.slotsLeft").value(100));
	}

}
