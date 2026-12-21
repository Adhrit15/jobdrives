package com.jobdrive.common;

import org.springframework.http.HttpStatus;

/**
 * A failure the client is expected to handle. {@code code} is stable and machine-readable
 * (the app switches on it); {@code message} is shown to the user, so keep it plain English.
 */
public class ApiException extends RuntimeException {

	private final HttpStatus status;
	private final String code;
	private final java.util.Map<String, Object> details = new java.util.LinkedHashMap<>();

	public ApiException(HttpStatus status, String code, String message) {
		super(message);
		this.status = status;
		this.code = code;
	}

	public HttpStatus getStatus() {
		return status;
	}

	public String getCode() {
		return code;
	}

	/** Extra fields for the response body, e.g. the email Google returned for a new account. */
	public ApiException with(String key, Object value) {
		details.put(key, value);
		return this;
	}

	public java.util.Map<String, Object> getDetails() {
		return details;
	}

}
