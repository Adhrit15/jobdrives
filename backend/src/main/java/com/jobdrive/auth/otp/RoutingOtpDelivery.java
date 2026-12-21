package com.jobdrive.auth.otp;

import java.util.Arrays;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;
import org.springframework.mail.MailException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Component;

import com.jobdrive.config.AuthProperties;
import com.jobdrive.config.AuthProperties.SenderType;

/**
 * Free delivery for now (D-17): SMS codes go to the log; email codes go to the log or SMTP.
 * A real SMS provider is chosen at deployment and plugs in here.
 */
@Component
class RoutingOtpDelivery implements OtpDelivery {

	private static final Logger log = LoggerFactory.getLogger(RoutingOtpDelivery.class);

	private final AuthProperties.Otp config;
	private final JavaMailSender mail;
	private final long ttlMinutes;
	private final boolean prod;

	RoutingOtpDelivery(AuthProperties props, JavaMailSender mail, Environment env) {
		this.config = props.otp();
		this.mail = mail;
		this.ttlMinutes = props.otpTtl().toMinutes();
		this.prod = Arrays.asList(env.getActiveProfiles()).contains("prod");
		if (prod && config.emailSender() == SenderType.LOG) {
			log.warn("No SMTP sender under the prod profile: email codes (verification, password reset) are off");
		}
		if (config.smsSender() == SenderType.SMTP) {
			throw new IllegalStateException("SMS OTPs can't be sent over SMTP; set jobdrive.auth.otp.sms-sender=LOG");
		}
	}

	/** Under the prod profile a LOG sender reaches nobody, so that channel is not offered (D-71). */
	@Override
	public boolean canDeliver(Channel channel) {
		SenderType sender = channel == Channel.SMS ? config.smsSender() : config.emailSender();
		return !(prod && sender == SenderType.LOG);
	}

	@Override
	public void deliver(Destination destination, String code) {
		if (!canDeliver(destination.channel())) {
			throw new IllegalStateException("no sender for " + destination.channel());
		}
		SenderType sender = destination.channel() == Channel.SMS ? config.smsSender() : config.emailSender();
		switch (sender) {
			case LOG -> log.warn("DEV OTP for {}: {} (LOG sender, never use in production)", destination.masked(), code);
			case SMTP -> sendEmail(destination, code);
		}
	}

	private void sendEmail(Destination destination, String code) {
		var msg = new SimpleMailMessage();
		msg.setFrom(config.emailFrom());
		msg.setTo(destination.value());
		msg.setSubject("Your JobDrives code: " + code);
		msg.setText("""
				Your JobDrives code is %s

				It expires in %d minutes. If you didn't ask for this code, you can ignore this email.

				JobDrives, built by BhaskyITSolutions
				""".formatted(code, ttlMinutes));
		try {
			mail.send(msg);
			log.info("OTP email sent to {}", destination.masked());
		}
		catch (MailException e) {
			log.error("OTP email to {} failed: {}", destination.masked(), e.getMessage());
			throw new OtpDeliveryException(e);
		}
	}

}
