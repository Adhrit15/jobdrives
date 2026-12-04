package com.jobdrive.seeker;

import static com.jobdrive.support.Api.body;
import static com.jobdrive.support.Api.read;
import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Year;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

import com.jobdrive.support.Api;
import com.jobdrive.support.IntegrationTest;

import tools.jackson.databind.json.JsonMapper;

class SeekerProfileIntegrationTest extends IntegrationTest {

	private static final String ADMIN_EMAIL = "admin@test.local";
	private static final String ADMIN_PASSWORD = "test-admin-password-123";
	private static final String PROFILE = "/api/v1/seeker/profile";

	@Autowired
	JdbcTemplate jdbc;

	@Autowired
	JsonMapper json;

	Api api;
	String mobile;
	String session;
	String access;

	@BeforeEach
	void signInSeeker() throws Exception {
		api = new Api(mvc);
		mobile = randomMobile();
		session = seekerSession(mobile);
		access = read(session, "$.accessToken");
	}

	private static int thisYear() {
		return Year.now(ZoneId.of("Asia/Kolkata")).getValue();
	}

	/** A valid profile; each override replaces one field (a null value removes it). */
	private String profile(Object... overrides) {
		Map<String, Object> p = new LinkedHashMap<>();
		p.put("fullName", "Ravi Kumar");
		p.put("degreeCode", "BTECH");
		p.put("branchCode", "CSE");
		p.put("batchYear", thisYear());
		p.put("aggregatePct", 72.5);
		p.put("cityCode", "BENGALURU");
		p.put("experienceMonths", 0);
		for (int i = 0; i < overrides.length; i += 2) {
			p.put((String) overrides[i], overrides[i + 1]);
		}
		return json.writeValueAsString(p);
	}

	private String adminAccess() throws Exception {
		return read(api.login(ADMIN_EMAIL, ADMIN_PASSWORD), "$.accessToken");
	}

	@Nested
	class Options {

		@Test
		void listsCodesAndTheYearRange() throws Exception {
			api.get("/api/v1/reference/profile-options", access)
				.andExpect(status().isOk())
				.andExpect(header().string("Cache-Control", "max-age=3600, private"))
				.andExpect(jsonPath("$.degrees[*].code", hasItem("BTECH")))
				.andExpect(jsonPath("$.degrees[*].code", hasItem("OTHER")))
				.andExpect(jsonPath("$.branches[*].code", hasItem("GENERAL")))
				.andExpect(jsonPath("$.cities[?(@.code == 'BENGALURU')].group", hasItem("Karnataka")))
				.andExpect(jsonPath("$.batchYears.min").value(thisYear() - 30))
				.andExpect(jsonPath("$.batchYears.max").value(thisYear() + 4));
		}

		@Test
		void retiredCodesAreHiddenAndRefused() throws Exception {
			jdbc.update("insert into branches (code, name, sort_order, active) values ('OLDX', 'Retired branch', 5, false) on conflict do nothing");
			api.get("/api/v1/reference/profile-options", access)
				.andExpect(jsonPath("$.branches[*].code", not(hasItem("OLDX"))));
			api.put(PROFILE, access, profile("branchCode", "OLDX"))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.branchCode").value("Choose an option from the list"));
		}

		@Test
		void staffCanReadThemToo() throws Exception {
			api.get("/api/v1/reference/profile-options", adminAccess()).andExpect(status().isOk());
		}

		@Test
		void needsSignIn() throws Exception {
			api.get("/api/v1/reference/profile-options", null).andExpect(status().isUnauthorized());
		}

	}

	@Nested
	class Onboarding {

		@Test
		void newSeekerHasNoProfileYet() throws Exception {
			assertThat((Boolean) read(session, "$.user.profileComplete")).isFalse();
			api.get(PROFILE, access)
				.andExpect(status().isNotFound())
				.andExpect(jsonPath("$.code").value("PROFILE_NOT_FOUND"));
		}

		@Test
		void savingCompletesTheProfile() throws Exception {
			api.put(PROFILE, access, profile("experienceMonths", 18, "experienceSummary", "  Support desk at a BPO  "))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.fullName").value("Ravi Kumar"))
				.andExpect(jsonPath("$.degreeName").value("B.Tech"))
				.andExpect(jsonPath("$.branchName").value("Computer Science and Engineering"))
				.andExpect(jsonPath("$.cityName").value("Bengaluru"))
				.andExpect(jsonPath("$.aggregatePct").value(72.5))
				.andExpect(jsonPath("$.experienceMonths").value(18))
				.andExpect(jsonPath("$.experienceSummary").value("Support desk at a BPO"));

			api.get("/api/v1/me", access)
				.andExpect(jsonPath("$.profileComplete").value(true))
				.andExpect(jsonPath("$.displayName").value("Ravi Kumar"));
			api.get(PROFILE, access).andExpect(status().isOk()).andExpect(jsonPath("$.batchYear").value(thisYear()));

			// The next sign-in (refresh) carries the flag too, so the app skips onboarding.
			String refreshed = body(api.post("/api/v1/auth/refresh", null,
					"{\"refreshToken\":\"%s\"}".formatted((String) read(session, "$.refreshToken"))));
			assertThat((Boolean) read(refreshed, "$.user.profileComplete")).isTrue();
		}

		@Test
		void savingAgainReplacesTheProfile() throws Exception {
			api.put(PROFILE, access, profile()).andExpect(status().isOk());
			api.put(PROFILE, access, profile("cityCode", "PUNE", "aggregatePct", 80))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.cityName").value("Pune"));
			assertThat(jdbc.queryForObject("select count(*) from seeker_profiles p join users u on u.id = p.user_id where u.phone = ?",
					Integer.class, "+91" + mobile)).isEqualTo(1);
		}

		@Test
		void textIsTidied() throws Exception {
			api.put(PROFILE, access, profile("fullName", "  Ravi   Kumar ", "degreeOther", "ignored unless Other",
					"experienceSummary", "   "))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.fullName").value("Ravi Kumar"))
				.andExpect(jsonPath("$.degreeOther").doesNotExist())
				.andExpect(jsonPath("$.experienceSummary").doesNotExist());
		}

		@Test
		void otherNeedsADescription() throws Exception {
			api.put(PROFILE, access, profile("degreeCode", "OTHER", "cityCode", "OTHER", "cityOther", " "))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
				.andExpect(jsonPath("$.errors.degreeOther").value("Tell us your degree"))
				.andExpect(jsonPath("$.errors.cityOther").value("Tell us your city"));

			api.put(PROFILE, access, profile("degreeCode", "OTHER", "degreeOther", "B.Voc  Software"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.degreeName").value("Other"))
				.andExpect(jsonPath("$.degreeOther").value("B.Voc Software"));
		}

		@Test
		void missingFieldsAreListed() throws Exception {
			api.put(PROFILE, access, "{}")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
				.andExpect(jsonPath("$.errors.fullName").value("Enter your full name"))
				.andExpect(jsonPath("$.errors.degreeCode").value("Choose your degree"))
				.andExpect(jsonPath("$.errors.branchCode").value("Choose your branch"))
				.andExpect(jsonPath("$.errors.batchYear").value("Enter your year of passing"))
				.andExpect(jsonPath("$.errors.aggregatePct").value("Enter your aggregate percentage"))
				.andExpect(jsonPath("$.errors.cityCode").value("Choose your city"));
		}

		@Test
		void valuesOutOfRangeAreRefused() throws Exception {
			String[][] cases = {
					{ "aggregatePct", "100.5", "Enter a percentage from 0 to 100" },
					{ "aggregatePct", "-1", "Enter a percentage from 0 to 100" },
					{ "aggregatePct", "72.555", "Use at most 2 decimal places" },
					{ "batchYear", String.valueOf(thisYear() + 5), "Enter a year from %d to %d".formatted(thisYear() - 30, thisYear() + 4) },
					{ "batchYear", String.valueOf(thisYear() - 31), "Enter a year from %d to %d".formatted(thisYear() - 30, thisYear() + 4) },
					{ "experienceMonths", "601", "Enter at most 50 years" },
					{ "experienceMonths", "-1", "Experience can't be negative" },
			};
			for (String[] c : cases) {
				Object value = c[1].contains(".") ? Double.valueOf(c[1]) : Integer.valueOf(c[1]);
				api.put(PROFILE, access, profile(c[0], value))
					.andExpect(status().isBadRequest())
					.andExpect(jsonPath("$.errors." + c[0]).value(c[2]));
			}
		}

		@Test
		void textRulesAreChecked() throws Exception {
			api.put(PROFILE, access, profile("fullName", "12345", "cityCode", "ATLANTIS",
					"experienceSummary", "x".repeat(501)))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.experienceSummary").value("Use at most 500 characters"));
			// Rule checks run once the annotations pass.
			api.put(PROFILE, access, profile("fullName", "12345", "cityCode", "ATLANTIS"))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.fullName").value("Enter your name using letters"))
				.andExpect(jsonPath("$.errors.cityCode").value("Choose an option from the list"));
			api.put(PROFILE, access, profile("fullName", "प्रिया शर्मा")).andExpect(status().isOk());
		}

		@Test
		void unreadableJsonGetsAStableCode() throws Exception {
			api.put(PROFILE, access, profile("batchYear", "twenty"))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("MALFORMED_REQUEST"));
		}

		@Test
		void staffHaveNoSeekerProfile() throws Exception {
			String admin = adminAccess();
			api.get(PROFILE, admin).andExpect(status().isForbidden());
			api.put(PROFILE, admin, profile()).andExpect(status().isForbidden());
			api.get("/api/v1/me", admin).andExpect(jsonPath("$.profileComplete").doesNotExist());
		}

	}

	@Nested
	class DeleteAccount {

		@Test
		void erasesTheSeekerAndSignsThemOut() throws Exception {
			api.put(PROFILE, access, profile()).andExpect(status().isOk());
			String userId = read(session, "$.user.id");

			api.delete("/api/v1/seeker/account", access).andExpect(status().isNoContent());

			Map<String, Object> row = jdbc.queryForMap("select status, phone, email, deleted_at from users where id = ?::uuid", userId);
			assertThat(row.get("status")).isEqualTo("DELETED");
			assertThat(row.get("phone")).isNull();
			assertThat(row.get("email")).isNull();
			assertThat(row.get("deleted_at")).isNotNull();
			assertThat(jdbc.queryForObject("select count(*) from seeker_profiles where user_id = ?::uuid", Integer.class, userId)).isZero();

			// Every session ends, including this access token (it would otherwise live 15 minutes).
			api.post("/api/v1/auth/refresh", null, "{\"refreshToken\":\"%s\"}".formatted((String) read(session, "$.refreshToken")))
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.code").value("REFRESH_INVALID"));
			api.get("/api/v1/me", access).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("REFRESH_INVALID"));
			api.put(PROFILE, access, profile()).andExpect(status().isUnauthorized());
			api.delete("/api/v1/seeker/account", access).andExpect(status().isUnauthorized());
			assertThat(jdbc.queryForObject("select count(*) from seeker_profiles where user_id = ?::uuid", Integer.class, userId)).isZero();
		}

		@Test
		void auditEntryHoldsNoPersonalData() throws Exception {
			api.put(PROFILE, access, profile()).andExpect(status().isOk());
			String userId = read(session, "$.user.id");
			api.delete("/api/v1/seeker/account", access).andExpect(status().isNoContent());

			Map<String, Object> entry = jdbc.queryForMap(
					"select actor_role, action, before::text as b, after::text as a from audit_log where entity_id = ? order by id desc limit 1", userId);
			assertThat(entry.get("actor_role")).isEqualTo("SEEKER");
			assertThat(entry.get("action")).isEqualTo("SEEKER_ACCOUNT_DELETED");
			assertThat(entry.get("a") + " " + entry.get("b")).doesNotContain(mobile, "Ravi");
		}

		@Test
		void theSameNumberStartsAFreshAccount() throws Exception {
			api.put(PROFILE, access, profile()).andExpect(status().isOk());
			String oldId = read(session, "$.user.id");
			api.delete("/api/v1/seeker/account", access).andExpect(status().isNoContent());

			String again = seekerSession(mobile);
			assertThat((String) read(again, "$.user.id")).isNotEqualTo(oldId);
			assertThat((Boolean) read(again, "$.user.profileComplete")).isFalse();
		}

		@Test
		void onlySeekersCanDeleteThisWay() throws Exception {
			api.delete("/api/v1/seeker/account", adminAccess()).andExpect(status().isForbidden());
		}

	}

}
