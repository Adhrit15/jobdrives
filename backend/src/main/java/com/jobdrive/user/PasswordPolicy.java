package com.jobdrive.user;

import java.security.SecureRandom;
import java.util.Locale;

import org.springframework.http.HttpStatus;

import com.jobdrive.common.ApiException;

/** Password rules for every account (D-30, D-71) and admin-issued temporary passwords. */
public final class PasswordPolicy {

	public static final int MIN_LENGTH = 10;
	public static final int MAX_LENGTH = 128;

	/** No 0/O, 1/l/I: temporary passwords are read out or typed from a message. */
	private static final String ALPHABET = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789";
	private static final SecureRandom RANDOM = new SecureRandom();

	private PasswordPolicy() {
	}

	public static void check(String password, String email) {
		if (password == null || password.length() < MIN_LENGTH) {
			throw weak("Use at least " + MIN_LENGTH + " characters.");
		}
		if (password.length() > MAX_LENGTH) {
			throw weak("Use at most " + MAX_LENGTH + " characters.");
		}
		if (email != null) {
			String local = email.toLowerCase(Locale.ROOT).split("@")[0];
			if (local.length() >= 4 && password.toLowerCase(Locale.ROOT).contains(local)) {
				throw weak("Don't include your email name in your password.");
			}
		}
		if (password.chars().distinct().count() < 5) {
			throw weak("Use a less repetitive password.");
		}
	}

	/** 16 random characters in groups of four, e.g. {@code k7Pq-Xm3d-9hRt-Wz2c} (about 92 bits). */
	public static String temporary() {
		StringBuilder sb = new StringBuilder(19);
		for (int i = 0; i < 16; i++) {
			if (i > 0 && i % 4 == 0) {
				sb.append('-');
			}
			sb.append(ALPHABET.charAt(RANDOM.nextInt(ALPHABET.length())));
		}
		return sb.toString();
	}

	private static ApiException weak(String message) {
		return new ApiException(HttpStatus.BAD_REQUEST, "PASSWORD_TOO_WEAK", message);
	}

}
