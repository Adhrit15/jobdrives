package com.jobdrive.auth.otp;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.junit.jupiter.api.Test;

class DestinationTest {

	@ParameterizedTest
	@CsvSource({
			"9876543210,       +919876543210",
			"98765 43210,      +919876543210",
			"098765-43210,     +919876543210",
			"919876543210,     +919876543210",
			"+91 98765 43210,  +919876543210",
			"+14155550123,     +14155550123" })
	void normalisesPhones(String raw, String expected) {
		assertThat(Destination.parse(raw)).contains(new Destination(Channel.SMS, expected));
	}

	@Test
	void lowerCasesEmails() {
		assertThat(Destination.parse("  Ravi.K@College.EDU ")).contains(new Destination(Channel.EMAIL, "ravi.k@college.edu"));
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "   ", "12345", "5876543210", "98765432101", "+12", "abc", "ravi@", "@x.com",
			"ravi@college", "98765abc10" })
	void rejectsInvalid(String raw) {
		assertThat(Destination.parse(raw)).isEmpty();
	}

	@Test
	void masksForLogs() {
		assertThat(new Destination(Channel.SMS, "+919876543210").masked()).isEqualTo("+91******3210");
		assertThat(new Destination(Channel.EMAIL, "ravi@x.com").masked()).isEqualTo("ra****@x.com");
	}

}
