package com.jobdrive.common;

import java.util.Map;

import org.springframework.http.HttpStatus;

/**
 * Rule checks that bean validation can't express (code lists, cross-field rules). Answers like
 * annotation failures: 400 {@code VALIDATION_FAILED} with {@code errors: {field: message}}.
 */
public class FieldErrorsException extends ApiException {

	private final Map<String, String> errors;

	public FieldErrorsException(Map<String, String> errors) {
		super(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Please check the highlighted fields.");
		this.errors = Map.copyOf(errors);
	}

	public Map<String, String> getErrors() {
		return errors;
	}

}
