package com.jobdrive.company;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.HashSet;
import java.util.Set;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import com.jobdrive.common.ApiException;
import com.jobdrive.user.PasswordPolicy;

class PolicyAndSlugTest {

	@ParameterizedTest
	@CsvSource({ "Wipro Ltd.,wipro-ltd", "  Tata  Consultancy   Services ,tata-consultancy-services", "Café Labs,cafe-labs",
			"A&B / C,a-b-c" })
	void slugs(String name, String slug) {
		assertThat(Company.slugify(name)).isEqualTo(slug);
	}

	@Test
	void temporaryPasswordsAreLongRandomAndPassThePolicy() {
		Set<String> seen = new HashSet<>();
		for (int i = 0; i < 200; i++) {
			String p = PasswordPolicy.temporary();
			assertThat(p).hasSize(19).doesNotContain("0", "O", "1", "l", "I");
			assertThatCode(() -> PasswordPolicy.check(p, "someone@x.test")).doesNotThrowAnyException();
			seen.add(p);
		}
		assertThat(seen).hasSize(200);
	}

	@Test
	void policyRejectsShortRepetitiveOrEmailBasedPasswords() {
		assertThatThrownBy(() -> PasswordPolicy.check("short", null)).isInstanceOf(ApiException.class);
		assertThatThrownBy(() -> PasswordPolicy.check("aaaaaaaaaaaaaaaa", null)).isInstanceOf(ApiException.class);
		assertThatThrownBy(() -> PasswordPolicy.check("priya.sharma2026!", "Priya.Sharma@wipro.test"))
			.hasMessageContaining("email name");
		assertThatCode(() -> PasswordPolicy.check("correct horse battery", "priya@wipro.test")).doesNotThrowAnyException();
	}

}
