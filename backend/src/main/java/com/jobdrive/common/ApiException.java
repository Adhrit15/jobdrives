package com.jobdrive.common;

import org.springframework.http.HttpStatus;

/**
 * A failure the client is expected to handle. {@code code} is stable and machine-readable
 * (the app switches on it); {@code message} is shown to the user, so keep it plain English.
 */
public class ApiException extends RuntimeException {

	private final HttpStatus status;
	private final String code;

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

}
