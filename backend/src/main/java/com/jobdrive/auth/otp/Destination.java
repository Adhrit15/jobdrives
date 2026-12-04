package com.jobdrive.auth.otp;

import java.util.Locale;
import java.util.Optional;
import java.util.regex.Pattern;

/**
 * A normalised OTP destination: an E.164 phone number or a lower-cased email address.
 * Indian numbers may be typed the way candidates usually write them (D-18 accepts any email).
 */
public record Destination(Channel channel, String value) {

	private static final Pattern EMAIL = Pattern.compile("^[^@\\s]{1,64}@[^@\\s]+\\.[^@\\s]{2,}$");
	private static final Pattern INDIAN_MOBILE = Pattern.compile("^[6-9]\\d{9}$");
	private static final Pattern E164 = Pattern.compile("^\\+[1-9]\\d{7,14}$");

	public static Optional<Destination> parse(String raw) {
		if (raw == null) {
			return Optional.empty();
		}
		String s = raw.strip();
		if (s.isEmpty() || s.length() > 254) {
			return Optional.empty();
		}
		if (s.contains("@")) {
			String email = s.toLowerCase(Locale.ROOT);
			return EMAIL.matcher(email).matches() ? Optional.of(new Destination(Channel.EMAIL, email))
					: Optional.empty();
		}
		return parsePhone(s).map(p -> new Destination(Channel.SMS, p));
	}

	private static Optional<String> parsePhone(String s) {
		String compact = s.replaceAll("[\\s\\-()]", "");
		if (compact.startsWith("+")) {
			return E164.matcher(compact).matches() ? Optional.of(compact) : Optional.empty();
		}
		if (!compact.chars().allMatch(Character::isDigit)) {
			return Optional.empty();
		}
		if (compact.length() == 12 && compact.startsWith("91")) {
			compact = compact.substring(2);
		}
		else if (compact.length() == 11 && compact.startsWith("0")) {
			compact = compact.substring(1);
		}
		return INDIAN_MOBILE.matcher(compact).matches() ? Optional.of("+91" + compact) : Optional.empty();
	}

	/** Safe for logs: +91******3210, ra****@example.com */
	public String masked() {
		if (channel == Channel.SMS) {
			return value.substring(0, 3) + "*".repeat(Math.max(0, value.length() - 7)) + value.substring(value.length() - 4);
		}
		int at = value.indexOf('@');
		String local = value.substring(0, at);
		String keep = local.length() <= 2 ? local.substring(0, 1) : local.substring(0, 2);
		return keep + "****" + value.substring(at);
	}

}
