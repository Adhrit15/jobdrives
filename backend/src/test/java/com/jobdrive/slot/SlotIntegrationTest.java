package com.jobdrive.slot;

import static com.jobdrive.support.Fixtures.json;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/** Interview slots (D-70): planning, first come earliest slot, and recruiter changes that reach the seeker. */
class SlotIntegrationTest extends IntegrationTest {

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

	String slots(Drive d) throws Exception {
		return Api.body(api.get("/api/v1/recruiter/drives/" + d.id() + "/slots", recruiter).andExpect(status().isOk()));
	}

	/** Enrolls a new seeker; returns [token, enrollmentId]. */
	String[] enroll(Drive d) throws Exception {
		String seeker = fx.seekerWithCv();
		String body = Api.body(api.post("/api/v1/seeker/drives/" + d.id() + "/enroll", seeker,
				json(Map.of("roleId", d.role()))).andExpect(status().isOk()));
		return new String[] { seeker, Api.read(body, "$.myEnrollment.id") };
	}

	String mySlotStart(String seeker) throws Exception {
		return Api.read(Api.body(api.get("/api/v1/seeker/enrollments", seeker)), "$[0].slot.startTime");
	}

	String lastNotice(String seeker, String field) throws Exception {
		return Api.read(Api.body(api.get("/api/v1/notifications", seeker)), "$.items[0]." + field);
	}

	@Test
	void theDayIsSplitIntoSlotsThatHoldTheWholeCap() throws Exception {
		Drive d = open("startTime", "10:00", "endTime", "17:00", "enrollmentCap", 30, "slotSize", 10);
		String json = slots(d);
		assertThat((List<?>) Api.read(json, "$")).hasSize(3);
		assertThat((List<String>) Api.read(json, "$[*].startTime")).containsExactly("10:00:00", "12:20:00", "14:40:00");
		assertThat((List<String>) Api.read(json, "$[*].endTime")).containsExactly("12:20:00", "14:40:00", "17:00:00");
		assertThat((List<Integer>) Api.read(json, "$[*].capacity")).containsExactly(10, 10, 10);
	}

	@Test
	void withoutAnEndTimeTheDayRunsEightHoursInSlotsOfTen() throws Exception {
		Map<String, Object> drive = Fixtures.drive();
		drive.remove("endTime");
		String body = Api.body(api.post("/api/v1/recruiter/drives", recruiter, json(drive)).andExpect(status().isCreated()));
		assertThat((String) Api.read(body, "$.endTime")).isEqualTo("18:00:00");
		assertThat((Integer) Api.read(body, "$.slotSize")).isEqualTo(10);
		String slots = Api.body(api.get("/api/v1/recruiter/drives/" + Api.read(body, "$.id") + "/slots", recruiter));
		assertThat((List<?>) Api.read(slots, "$")).hasSize(10);
	}

	@Test
	void aDayTooShortForItsSlotsOrEndingBeforeItStartsIsRefused() throws Exception {
		api.post("/api/v1/recruiter/drives", recruiter, json(Fixtures.drive("endTime", "09:30")))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.errors.endTime").exists());
		api.post("/api/v1/recruiter/drives", recruiter,
				json(Fixtures.drive("endTime", "11:00", "enrollmentCap", 500, "slotSize", 1)))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.errors.slotSize").exists());
	}

	@Test
	void theFirstToEnrollGetTheEarliestSlotAndAFreedPlaceIsReused() throws Exception {
		Drive d = open("startTime", "10:00", "endTime", "13:00", "enrollmentCap", 6, "slotSize", 2, "roles",
				List.of(Fixtures.role("Java Developer", "openings", 2)));
		String[] a = enroll(d);
		String[] b = enroll(d);
		String[] c = enroll(d);
		assertThat(mySlotStart(a[0])).isEqualTo("10:00:00");
		assertThat(mySlotStart(b[0])).isEqualTo("10:00:00");
		assertThat(mySlotStart(c[0])).isEqualTo("11:00:00");
		assertThat(lastNotice(c[0], "body")).contains("Your interview slot is 11:00 AM to 12:00 PM");
		assertThat((List<Integer>) Api.read(slots(d), "$[*].filled")).containsExactly(2, 1, 0);

		// The browse view and the recruiter's roster carry the slot too.
		api.get("/api/v1/seeker/drives/" + d.id(), c[0]).andExpect(jsonPath("$.myEnrollment.slot.number").value(2));
		api.get("/api/v1/recruiter/drives/" + d.id() + "/enrollments", recruiter)
			.andExpect(jsonPath("$.enrollees[2].slot.startTime").value("11:00:00"));

		api.post("/api/v1/seeker/enrollments/" + a[1] + "/withdraw", a[0], null).andExpect(status().isNoContent());
		assertThat((List<Integer>) Api.read(slots(d), "$[*].filled")).containsExactly(1, 1, 0);
		String[] e = enroll(d);
		assertThat(mySlotStart(e[0])).isEqualTo("10:00:00");
	}

	@Test
	void retimingASlotUpdatesAndNotifiesEveryoneInIt() throws Exception {
		Drive d = open("startTime", "10:00", "endTime", "13:00", "enrollmentCap", 6, "slotSize", 2, "roles",
				List.of(Fixtures.role("Java Developer", "openings", 2)));
		String[] a = enroll(d);
		String[] b = enroll(d);
		String[] c = enroll(d);
		String second = Api.read(slots(d), "$[1].id");

		api.put("/api/v1/recruiter/drives/" + d.id() + "/slots/" + second, recruiter,
				json(Map.of("startTime", "11:30", "endTime", "12:15")))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$[1].startTime").value("11:30:00"));

		assertThat(mySlotStart(c[0])).isEqualTo("11:30:00");
		assertThat(lastNotice(c[0], "kind")).isEqualTo("SLOT_CHANGED");
		assertThat(lastNotice(c[0], "body")).contains("is now 11:30 AM to 12:15 PM").contains("was 11:00 AM");
		// People in other slots hear nothing.
		assertThat(lastNotice(a[0], "kind")).isEqualTo("ENROLLMENT_CONFIRMED");
		assertThat(lastNotice(b[0], "kind")).isEqualTo("ENROLLMENT_CONFIRMED");

		api.put("/api/v1/recruiter/drives/" + d.id() + "/slots/" + second, recruiter,
				json(Map.of("startTime", "12:00", "endTime", "11:00")))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.errors.endTime").exists());
		api.put("/api/v1/recruiter/drives/" + d.id() + "/slots/" + second, fx.recruiter(),
				json(Map.of("startTime", "11:00", "endTime", "12:00")))
			.andExpect(status().isNotFound());
	}

	@Test
	void aRecruiterCanMoveOneCandidateToAnotherSlot() throws Exception {
		Drive d = open("startTime", "10:00", "endTime", "13:00", "enrollmentCap", 6, "slotSize", 2, "roles",
				List.of(Fixtures.role("Java Developer", "openings", 2)));
		String[] a = enroll(d);
		String last = Api.read(slots(d), "$[2].id");

		api.put("/api/v1/recruiter/enrollments/" + a[1] + "/slot", recruiter, json(Map.of("slotId", last)))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$[2].filled").value(1))
			.andExpect(jsonPath("$[0].filled").value(0));
		assertThat(mySlotStart(a[0])).isEqualTo("12:00:00");
		assertThat(lastNotice(a[0], "kind")).isEqualTo("SLOT_CHANGED");

		String otherDrive = open().id();
		String foreign = Api.read(Api.body(api.get("/api/v1/recruiter/drives/" + otherDrive + "/slots", recruiter)),
				"$[0].id");
		api.put("/api/v1/recruiter/enrollments/" + a[1] + "/slot", recruiter, json(Map.of("slotId", foreign)))
			.andExpect(status().isNotFound());
	}

	@Test
	void changingTheDrivesHoursReplansAndTellsThoseWhoseTimeMoved() throws Exception {
		Map<String, Object> input = Fixtures.drive("startTime", "10:00", "endTime", "13:00", "enrollmentCap", 6,
				"slotSize", 2, "roles", List.of(Fixtures.role("Java Developer", "openings", 2)));
		String created = Api.body(api.post("/api/v1/recruiter/drives", recruiter, json(input)));
		String id = Api.read(created, "$.id");
		api.post("/api/v1/recruiter/drives/" + id + "/publish", recruiter, null).andExpect(status().isOk());
		Drive d = new Drive(id, Api.read(created, "$.roles[0].id"));
		String[] a = enroll(d);
		String[] b = enroll(d);
		String[] c = enroll(d);

		input.put("roles", List.of(Fixtures.role("Java Developer", "openings", 2)));
		input.put("startTime", "10:00");
		input.put("endTime", "16:00");
		api.put("/api/v1/recruiter/drives/" + id, recruiter, json(input)).andExpect(status().isOk());

		assertThat((List<String>) Api.read(slots(d), "$[*].startTime")).containsExactly("10:00:00", "12:00:00",
				"14:00:00");
		// The first two keep 10:00 but their slot is longer; the third moves from 11:00 to 12:00.
		assertThat(mySlotStart(a[0])).isEqualTo("10:00:00");
		assertThat(mySlotStart(c[0])).isEqualTo("12:00:00");
		assertThat(lastNotice(c[0], "kind")).isEqualTo("SLOT_CHANGED");
		assertThat(lastNotice(b[0], "kind")).isEqualTo("SLOT_CHANGED");
		assertThat(lastNotice(b[0], "body")).contains("10:00 AM to 12:00 PM");
	}

	@Test
	void rejectedCandidatesLoseTheirSlot() throws Exception {
		Drive d = open("approvalMode", "MANUAL", "startTime", "10:00", "endTime", "13:00", "enrollmentCap", 6,
				"slotSize", 2, "roles", List.of(Fixtures.role("Java Developer", "openings", 2)));
		String[] a = enroll(d);
		assertThat(lastNotice(a[0], "body")).contains("Your interview slot is 10:00 AM");
		api.post("/api/v1/recruiter/enrollments/" + a[1] + "/reject", recruiter, null)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.slot").doesNotExist());
		assertThat((List<Integer>) Api.read(slots(d), "$[*].filled")).containsExactly(0, 0, 0);
	}

}
