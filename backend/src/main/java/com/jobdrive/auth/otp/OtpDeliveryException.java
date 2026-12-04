package com.jobdrive.auth.otp;

import org.springframework.http.HttpStatus;

import com.jobdrive.common.ApiException;

public class OtpDeliveryException extends ApiException {

	public OtpDeliveryException(Throwable cause) {
		super(HttpStatus.SERVICE_UNAVAILABLE, "OTP_DELIVERY_FAILED",
				"We couldn't send your code right now. Please try again in a few minutes.");
		initCause(cause);
	}

}
