package com.jobdrive.company;

import static com.jobdrive.support.Api.body;
import static com.jobdrive.support.Api.read;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

import com.jobdrive.support.Api;
import com.jobdrive.support.IntegrationTest;

class AdminIntegrationTest extends IntegrationTest {

	private static final String ADMIN_EMAIL = "admin@test.local";
	private static final String ADMIN_PASSWORD = "test-admin-password-123";
	private static final String NEW_PASSWORD = "Recruiter-pass-2026!";

	@Autowired
	JdbcTemplate jdbc;

	Api api;
	String admin;

	@BeforeEach
	void signInAdmin() throws Exception {
		api = new Api(mvc);
		admin = read(api.login(ADMIN_EMAIL, ADMIN_PASSWORD), "$.accessToken");
	}

	// ---------- helpers ----------

	private static String unique(String prefix) {
		return prefix + " " + UUID.randomUUID().toString().substring(0, 8);
	}

	private String createCompany(String name) throws Exception {
		return read(body(api.post("/api/v1/admin/companies", admin, "{\"name\":\"%s\"}".formatted(name))
			.andExpect(status().isCreated())), "$.id");
	}

	/** Returns {id, email, temporaryPassword}. */
	private Map<String, String> createRecruiter(String companyId) throws Exception {
		String email = "r" + UUID.randomUUID().toString().substring(0, 8) + "@company.test";
		String json = body(api.post("/api/v1/admin/recruiters", admin,
				"{\"companyId\":\"%s\",\"displayName\":\"Priya Sharma\",\"email\":\"%s\"}".formatted(companyId, email))
			.andExpect(status().isCreated()));
		return Map.of("id", read(json, "$.recruiter.id"), "email", email, "temporaryPassword",
				read(json, "$.temporaryPassword"));
	}

	/** A recruiter who has already replaced the temporary password. Returns {id, email, access}. */
	private Map<String, String> activeRecruiter(String companyId) throws Exception {
		Map<String, String> r = createRecruiter(companyId);
		String temp = read(api.login(r.get("email"), r.get("temporaryPassword")), "$.accessToken");
		String session = body(api.post("/api/v1/me/password", temp,
				"{\"currentPassword\":\"%s\",\"newPassword\":\"%s\"}".formatted(r.get("temporaryPassword"), NEW_PASSWORD))
			.andExpect(status().isOk()));
		return Map.of("id", r.get("id"), "email", r.get("email"), "access", read(session, "$.accessToken"));
	}

	// ---------- companies ----------

	@Nested
	class Companies {

		@Test
		void createAndList() throws Exception {
			String name = unique("Wipro");
			String id = createCompany(name);
			api.get("/api/v1/admin/companies", admin)
				.andExpect(status().isOk())
				.andExpect(jsonPath("$[?(@.id == '%s')].name".formatted(id)).value(name))
				.andExpect(jsonPath("$[?(@.id == '%s')].recruiterCount".formatted(id)).value(0));
		}

		@Test
		void nearDuplicateNamesAreRejected() throws Exception {
			String base = unique("Acme Tech");
			createCompany(base);
			api.post("/api/v1/admin/companies", admin, "{\"name\":\"  %s.  \"}".formatted(base.toUpperCase()))
				.andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("COMPANY_EXISTS"));
		}

		@Test
		void blankOrSymbolOnlyNamesAreRejected() throws Exception {
			api.post("/api/v1/admin/companies", admin, "{\"name\":\"  \"}")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));
			api.post("/api/v1/admin/companies", admin, "{\"name\":\"!!!\"}")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("NAME_INVALID"));
		}

		@Test
		void deactivatingACompanyBlocksItsRecruiters() throws Exception {
			String company = createCompany(unique("Paused Co"));
			Map<String, String> r = activeRecruiter(company);

			api.patch("/api/v1/admin/companies/" + company, admin, "{\"active\":false}")
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.active").value(false));

			api.post("/api/v1/auth/login", null, "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(r.get("email"), NEW_PASSWORD))
				.andExpect(status().isForbidden())
				.andExpect(jsonPath("$.code").value("COMPANY_INACTIVE"));
			api.post("/api/v1/admin/recruiters", admin,
					"{\"companyId\":\"%s\",\"displayName\":\"X\",\"email\":\"x%s@c.test\"}".formatted(company, UUID.randomUUID()))
				.andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("COMPANY_INACTIVE"));
		}

	}

	// ---------- recruiters ----------

	@Nested
	class Recruiters {

		@Test
		void createdRecruiterGetsAOneTimeTemporaryPassword() throws Exception {
			String company = createCompany(unique("Infosys"));
			Map<String, String> r = createRecruiter(company);

			assertThat(r.get("temporaryPassword")).matches("[A-Za-z2-9]{4}(-[A-Za-z2-9]{4}){3}");
			api.get("/api/v1/admin/recruiters?companyId=" + company, admin)
				.andExpect(status().isOk())
				.andExpect(jsonPath("$[0].email").value(r.get("email")))
				.andExpect(jsonPath("$[0].companyId").value(company))
				.andExpect(jsonPath("$[0].mustChangePassword").value(true))
				.andExpect(jsonPath("$[0].temporaryPassword").doesNotExist());
			api.get("/api/v1/admin/companies", admin)
				.andExpect(jsonPath("$[?(@.id == '%s')].recruiterCount".formatted(company)).value(1));
		}

		@Test
		void emailMustBeUnique() throws Exception {
			String company = createCompany(unique("TCS"));
			Map<String, String> r = createRecruiter(company);
			api.post("/api/v1/admin/recruiters", admin,
					"{\"companyId\":\"%s\",\"displayName\":\"Dup\",\"email\":\"%s\"}".formatted(company, r.get("email").toUpperCase()))
				.andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("EMAIL_IN_USE"));
		}

		@Test
		void temporaryPasswordOnlyUnlocksMeAndPasswordChange() throws Exception {
			Map<String, String> r = createRecruiter(createCompany(unique("HCL")));
			String session = api.login(r.get("email"), r.get("temporaryPassword"));
			assertThat((Boolean) read(session, "$.user.mustChangePassword")).isTrue();
			assertThat((String) read(session, "$.user.displayName")).isEqualTo("Priya Sharma");
			String temp = read(session, "$.accessToken");

			api.get("/api/v1/me", temp).andExpect(status().isOk());
			api.get("/api/v1/recruiter/drives", temp)
				.andExpect(status().isForbidden())
				.andExpect(jsonPath("$.code").value("PASSWORD_CHANGE_REQUIRED"));
		}

		@Test
		void passwordChangeEnforcesPolicyThenUnlocksTheAccount() throws Exception {
			Map<String, String> r = createRecruiter(createCompany(unique("Tech Mahindra")));
			String temp = read(api.login(r.get("email"), r.get("temporaryPassword")), "$.accessToken");
			String oldRefresh = read(api.login(r.get("email"), r.get("temporaryPassword")), "$.refreshToken");

			api.post("/api/v1/me/password", temp, "{\"currentPassword\":\"wrong-wrong-wrong\",\"newPassword\":\"%s\"}".formatted(NEW_PASSWORD))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("CURRENT_PASSWORD_WRONG"));
			api.post("/api/v1/me/password", temp, "{\"currentPassword\":\"%s\",\"newPassword\":\"short\"}".formatted(r.get("temporaryPassword")))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("PASSWORD_TOO_WEAK"));

			String changed = body(api.post("/api/v1/me/password", temp,
					"{\"currentPassword\":\"%s\",\"newPassword\":\"%s\"}".formatted(r.get("temporaryPassword"), NEW_PASSWORD))
				.andExpect(status().isOk()));
			assertThat((Boolean) read(changed, "$.user.mustChangePassword")).isFalse();

			// Other sessions are signed out; the new token reaches recruiter routes.
			api.post("/api/v1/auth/refresh", null, "{\"refreshToken\":\"%s\"}".formatted(oldRefresh))
				.andExpect(status().isUnauthorized());
			api.get("/api/v1/recruiter/drives", (String) read(changed, "$.accessToken")).andExpect(status().isOk());
			api.post("/api/v1/auth/login", null, "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(r.get("email"), r.get("temporaryPassword")))
				.andExpect(status().isUnauthorized());
		}

		@Test
		void disableBlocksSignInAndRefreshThenEnableRestores() throws Exception {
			Map<String, String> r = activeRecruiter(createCompany(unique("Cognizant")));
			String refresh = read(api.login(r.get("email"), NEW_PASSWORD), "$.refreshToken");

			api.patch("/api/v1/admin/recruiters/" + r.get("id"), admin, "{\"status\":\"DISABLED\"}")
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status").value("DISABLED"));
			api.post("/api/v1/auth/login", null, "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(r.get("email"), NEW_PASSWORD))
				.andExpect(status().isForbidden())
				.andExpect(jsonPath("$.code").value("ACCOUNT_DISABLED"));
			api.post("/api/v1/auth/refresh", null, "{\"refreshToken\":\"%s\"}".formatted(refresh))
				.andExpect(status().isUnauthorized());

			api.patch("/api/v1/admin/recruiters/" + r.get("id"), admin, "{\"status\":\"ACTIVE\"}").andExpect(status().isOk());
			api.post("/api/v1/auth/login", null, "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(r.get("email"), NEW_PASSWORD))
				.andExpect(status().isOk());
		}

		@Test
		void resetPasswordIssuesANewTemporaryPassword() throws Exception {
			Map<String, String> r = activeRecruiter(createCompany(unique("Accenture")));
			String json = body(api.post("/api/v1/admin/recruiters/" + r.get("id") + "/reset-password", admin, null)
				.andExpect(status().isOk()));
			String temp = read(json, "$.temporaryPassword");

			api.post("/api/v1/auth/login", null, "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(r.get("email"), NEW_PASSWORD))
				.andExpect(status().isUnauthorized());
			assertThat((Boolean) read(api.login(r.get("email"), temp), "$.user.mustChangePassword")).isTrue();
		}

		@Test
		void onlyAdminsReachAdminRoutes() throws Exception {
			Map<String, String> r = activeRecruiter(createCompany(unique("Capgemini")));
			api.get("/api/v1/admin/companies", r.get("access")).andExpect(status().isForbidden());
		}

		@Test
		void seekersWithoutAPasswordCanSetOne() throws Exception {
			String mobile = randomMobile();
			String challenge = read(body(api.post("/api/v1/auth/otp/request", null, "{\"destination\":\"%s\"}".formatted(mobile))), "$.challengeId");
			String seeker = read(body(api.post("/api/v1/auth/otp/verify", null,
					"{\"challengeId\":\"%s\",\"code\":\"%s\"}".formatted(challenge, otpOutbox.lastCode("+91" + mobile)))), "$.accessToken");
			// D-71: accounts made with a code (or Google) may add a password; no current one is asked for.
			api.post("/api/v1/me/password", seeker, "{\"currentPassword\":\"\",\"newPassword\":\"%s\"}".formatted(NEW_PASSWORD))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.user.hasPassword").value(true));
		}

	}

	// ---------- audit ----------

	@Nested
	class Audit {

		@Test
		void adminActionsAreAuditedWithActorAndRequestIdAndNoSecrets() throws Exception {
			String company = createCompany(unique("Audited"));
			Map<String, String> r = createRecruiter(company);

			String json = body(api.get("/api/v1/admin/audit?entityType=USER&entityId=" + r.get("id"), admin)
				.andExpect(status().isOk()));
			assertThat((List<String>) read(json, "$.items[*].action")).containsExactly("RECRUITER_CREATED");
			assertThat((String) read(json, "$.items[0].actorRole")).isEqualTo("ADMIN");
			assertThat((String) read(json, "$.items[0].after.companyId")).isEqualTo(company);
			assertThat((String) read(json, "$.items[0].requestId")).matches("[0-9a-f\\-]{36}");
			assertThat(json).doesNotContain(r.get("temporaryPassword"));

			api.get("/api/v1/admin/audit?entityType=COMPANY&entityId=" + company, admin)
				.andExpect(jsonPath("$.items[*].action", hasItem("COMPANY_CREATED")));
		}

		@Test
		void passwordChangeIsAuditedWithoutThePassword() throws Exception {
			Map<String, String> r = activeRecruiter(createCompany(unique("Pwd Audit")));
			String json = body(api.get("/api/v1/admin/audit?entityId=" + r.get("id"), admin));
			assertThat((List<String>) read(json, "$.items[*].action")).containsExactly("PASSWORD_CHANGED", "RECRUITER_CREATED");
			assertThat((String) read(json, "$.items[0].actorRole")).isEqualTo("RECRUITER");
			assertThat(json).doesNotContain(NEW_PASSWORD);
		}

		@Test
		void pagesNewestFirst() throws Exception {
			for (int i = 0; i < 3; i++) {
				createCompany(unique("Paged"));
			}
			String first = body(api.get("/api/v1/admin/audit?entityType=COMPANY&limit=2", admin));
			List<Integer> ids = read(first, "$.items[*].id");
			assertThat(ids).hasSize(2);
			assertThat(ids.get(0)).isGreaterThan(ids.get(1));
			Number next = read(first, "$.nextBefore");
			String second = body(api.get("/api/v1/admin/audit?entityType=COMPANY&limit=2&before=" + next, admin));
			assertThat((List<Integer>) read(second, "$.items[*].id")).allMatch(id -> id < ids.get(1));
		}

		@Test
		void bootstrapIsAudited() throws Exception {
			api.get("/api/v1/admin/audit?entityType=USER", admin)
				.andExpect(jsonPath("$.items[*].action", hasItem("ADMIN_BOOTSTRAPPED")))
				.andExpect(jsonPath("$.items[0].at", matchesPattern("\\d{4}-.*")));
		}

		@Test
		void auditLogIsAppendOnlyInTheDatabase() {
			assertThatThrownBy(() -> jdbc.update("update audit_log set action = 'TAMPERED'"))
				.hasMessageContaining("append-only");
			assertThatThrownBy(() -> jdbc.update("delete from audit_log"))
				.hasMessageContaining("append-only");
		}

	}

}
