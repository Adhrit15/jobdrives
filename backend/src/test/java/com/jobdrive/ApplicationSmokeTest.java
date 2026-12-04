package com.jobdrive;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;

@SpringBootTest
@AutoConfigureMockMvc
@Import(TestcontainersConfiguration.class)
class ApplicationSmokeTest {

	@Autowired
	MockMvc mvc;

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
	void flywayBaselineApplied() {
		Integer applied = jdbc.queryForObject(
				"select count(*) from flyway_schema_history where success and version = '1'", Integer.class);
		assertThat(applied).isEqualTo(1);
		Integer citext = jdbc.queryForObject("select count(*) from pg_extension where extname = 'citext'",
				Integer.class);
		assertThat(citext).isEqualTo(1);
	}

}
