package com.jobdrive.auth.otp;

/** Sends a one-time code to the candidate. Throws {@link OtpDeliveryException} if it can't. */
public interface OtpDelivery {

	void deliver(Destination destination, String code);

	/** False when nothing would reach the person, e.g. no SMTP server in production. */
	default boolean canDeliver(Channel channel) {
		return true;
	}

}
