package com.jobdrive.auth.otp;

/** Sends a one-time code to the candidate. Throws {@link OtpDeliveryException} if it can't. */
public interface OtpDelivery {

	void deliver(Destination destination, String code);

}
