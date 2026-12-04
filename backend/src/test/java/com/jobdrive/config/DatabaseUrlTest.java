package com.jobdrive.config;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatIllegalArgumentException;

import org.junit.jupiter.api.Test;

class DatabaseUrlTest {

	@Test
	void neonPooledStringBecomesDirectJdbcUrlWithSslAndCredentials() {
		var p = DatabaseUrl.toSpringProperties(
				"postgresql://jd_owner:p%40ss%2Bw0rd@ep-cool-sun-123-pooler.ap-southeast-1.aws.neon.tech/neondb?sslmode=require&channel_binding=require");
		assertThat(p).containsEntry("spring.datasource.url",
				"jdbc:postgresql://ep-cool-sun-123.ap-southeast-1.aws.neon.tech:5432/neondb?sslmode=require")
			.containsEntry("spring.datasource.username", "jd_owner")
			.containsEntry("spring.datasource.password", "p@ss+w0rd");
	}

	@Test
	void renderStyleUrlWithPortAndNoQuery() {
		var p = DatabaseUrl.toSpringProperties("postgres://u:pw@db.internal:6543/jobdrive");
		assertThat(p).containsEntry("spring.datasource.url", "jdbc:postgresql://db.internal:6543/jobdrive");
	}

	@Test
	void otherSchemesAreRefused() {
		assertThatIllegalArgumentException().isThrownBy(() -> DatabaseUrl.toSpringProperties("mysql://u:p@h/db"));
	}

}
