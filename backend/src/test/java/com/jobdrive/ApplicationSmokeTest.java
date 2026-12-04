package com.jobdrive;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

import com.jobdrive.support.IntegrationTest;

class ApplicationSmokeTest extends IntegrationTest {

	@Autowired
	JdbcTemplate jdbc;

	@Test
	void healthIsPublic() throws Exception {
		mvc.perform(get("/actuator/health")).andExpect(status().isOk());
	}

	@Test
	void everythingElseRequiresAuth() throws Exception {
		mvc.perform(get("/api/v1/drives")).andExpect(status().isUnauthorized());
	}

	@Test
	void everyResponseCarriesARequestId() throws Exception {
		mvc.perform(get("/actuator/health").header("X-Request-Id", "abc12345-trace"))
			.andExpect(header().string("X-Request-Id", "abc12345-trace"));
		mvc.perform(get("/actuator/health").header("X-Request-Id", "bad id\r\nInjected: x"))
			.andExpect(header().string("X-Request-Id", org.hamcrest.Matchers.matchesPattern("[0-9a-f\\-]{36}")));
	}

	@Test
	void migrationsApplied() {
		Integer applied = jdbc.queryForObject(
				"select count(*) from flyway_schema_history where success and version in ('1','2')", Integer.class);
		assertThat(applied).isEqualTo(2);
		Integer citext = jdbc.queryForObject("select count(*) from pg_extension where extname = 'citext'",
				Integer.class);
		assertThat(citext).isEqualTo(1);
	}

}
