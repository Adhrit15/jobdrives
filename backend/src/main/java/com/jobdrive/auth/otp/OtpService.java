package com.jobdrive.auth.otp;

import java.nio.charset.StandardCharsets;
import java.security.InvalidKeyException;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.util.HexFormat;
import java.util.UUID;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.ApiException;
import com.jobdrive.config.AuthProperties;
import com.jobdrive.config.SecurityProperties;

/**
 * Issues and checks one-time codes (D-20). Codes are never stored: only
 * HMAC-SHA256(pepper, challengeId + ":" + code), compared in constant time.
 */
@Service
public class OtpService {

	public static final String INVALID_CODE = "OTP_INVALID";

	private final OtpChallengeRepository challenges;
	private final AuthProperties props;
	private final SecretKeySpec pepper;
	private final Clock clock;
	private final SecureRandom random = new SecureRandom();

	OtpService(OtpChallengeRepository challenges, AuthProperties props, SecurityProperties security, Clock clock) {
		this.challenges = challenges;
		this.props = props;
		this.pepper = new SecretKeySpec(security.otpPepper().getBytes(StandardCharsets.UTF_8), "HmacSHA256");
		this.clock = clock;
	}

	public record Issued(OtpChallenge challenge, String code) {
	}

	@Transactional
	public Issued issue(Destination destination) {
		Instant now = clock.instant();
		UUID id = UUID.randomUUID();
		String code = "%06d".formatted(random.nextInt(1_000_000));
		var challenge = new OtpChallenge(id, destination, hash(id, code), now, now.plus(props.otpTtl()));
		challenges.save(challenge);
		return new Issued(challenge, code);
	}

	/**
	 * Checks a code and consumes the challenge on success. A wrong code still counts as an
	 * attempt, so the attempt count is committed even though we throw.
	 *
	 * @return the verified destination
	 */
	@Transactional(noRollbackFor = ApiException.class)
	public Destination verify(UUID challengeId, String code) {
		Instant now = clock.instant();
		OtpChallenge c = challenges.findForUpdate(challengeId).orElseThrow(OtpService::invalid);
		if (!c.isUsable(now, props.otpMaxAttempts())) {
			throw invalid();
		}
		c.recordAttempt();
		byte[] expected = c.getCodeHash().getBytes(StandardCharsets.US_ASCII);
		byte[] actual = hash(challengeId, code == null ? "" : code.strip()).getBytes(StandardCharsets.US_ASCII);
		if (!MessageDigest.isEqual(expected, actual)) {
			throw invalid();
		}
		c.consume(now);
		return new Destination(c.getChannel(), c.getDestination());
	}

	private static ApiException invalid() {
		return new ApiException(HttpStatus.BAD_REQUEST, INVALID_CODE,
				"That code is wrong or has expired. Check it, or ask for a new code.");
	}

	private String hash(UUID challengeId, String code) {
		try {
			Mac mac = Mac.getInstance("HmacSHA256");
			mac.init(pepper);
			byte[] out = mac.doFinal((challengeId + ":" + code).getBytes(StandardCharsets.UTF_8));
			return HexFormat.of().formatHex(out);
		}
		catch (NoSuchAlgorithmException | InvalidKeyException e) {
			throw new IllegalStateException(e);
		}
	}

}
