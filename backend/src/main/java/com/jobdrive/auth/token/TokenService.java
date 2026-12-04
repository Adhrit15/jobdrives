package com.jobdrive.auth.token;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.ApiException;
import com.jobdrive.config.AuthProperties;
import com.jobdrive.config.SecurityConfig;
import com.jobdrive.user.User;

/**
 * Access JWTs (15 min) and rotating refresh tokens (30 days) with reuse detection (D-19):
 * presenting an already-rotated refresh token revokes the whole login family, because it
 * means the token was copied.
 */
@Service
public class TokenService {

	private static final Logger log = LoggerFactory.getLogger(TokenService.class);

	private final JwtEncoder jwtEncoder;
	private final RefreshTokenRepository refreshTokens;
	private final AuthProperties props;
	private final Clock clock;
	private final SecureRandom random = new SecureRandom();

	TokenService(JwtEncoder jwtEncoder, RefreshTokenRepository refreshTokens, AuthProperties props, Clock clock) {
		this.jwtEncoder = jwtEncoder;
		this.refreshTokens = refreshTokens;
		this.props = props;
		this.clock = clock;
	}

	/** Starts a new login family. */
	@Transactional
	public TokenPair issue(User user) {
		return issue(user, UUID.randomUUID(), clock.instant());
	}

	/**
	 * Rotates a refresh token. Returns the user id the new pair belongs to through
	 * {@link Rotation}; the caller re-checks the user is still active.
	 */
	@Transactional(noRollbackFor = ApiException.class)
	public Rotation rotate(String rawRefreshToken) {
		Instant now = clock.instant();
		RefreshToken current = refreshTokens.findByHashForUpdate(sha256(rawRefreshToken))
			.orElseThrow(TokenService::invalid);
		if (current.isRevoked()) {
			int n = refreshTokens.revokeFamily(current.getFamilyId(), now);
			log.warn("Refresh token reuse detected for user {}; revoked {} tokens in family", current.getUserId(), n);
			throw invalid();
		}
		if (current.isExpired(now)) {
			throw invalid();
		}
		current.revoke(now);
		return new Rotation(current.getUserId(), current.getFamilyId());
	}

	public record Rotation(UUID userId, UUID familyId) {
	}

	/** Second half of a rotation, once the caller has loaded and checked the user. */
	@Transactional
	public TokenPair issueInFamily(User user, UUID familyId) {
		return issue(user, familyId, clock.instant());
	}

	/** Logout: revoke every token of this login. Unknown tokens are ignored (idempotent). */
	@Transactional
	public void revoke(String rawRefreshToken) {
		refreshTokens.findByHashForUpdate(sha256(rawRefreshToken))
			.ifPresent(t -> refreshTokens.revokeFamily(t.getFamilyId(), clock.instant()));
	}

	@Transactional
	public void revokeAll(UUID userId) {
		refreshTokens.revokeAllForUser(userId, clock.instant());
	}

	private TokenPair issue(User user, UUID familyId, Instant now) {
		Instant accessExpiry = now.plus(props.accessTokenTtl());
		JwtClaimsSet.Builder builder = JwtClaimsSet.builder()
			.issuer(SecurityConfig.ISSUER)
			.subject(user.getId().toString())
			.claim(SecurityConfig.ROLE_CLAIM, user.getRole().name())
			.issuedAt(now)
			.expiresAt(accessExpiry);
		if (user.isMustChangePassword()) {
			builder.claim(SecurityConfig.PASSWORD_CHANGE_CLAIM, true);
		}
		JwtClaimsSet claims = builder.build();
		String access = jwtEncoder
			.encode(JwtEncoderParameters.from(JwsHeader.with(MacAlgorithm.HS256).build(), claims))
			.getTokenValue();

		byte[] bytes = new byte[32];
		random.nextBytes(bytes);
		String refresh = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
		refreshTokens.save(new RefreshToken(user.getId(), familyId, sha256(refresh), now,
				now.plus(props.refreshTokenTtl())));
		return new TokenPair(access, props.accessTokenTtl().toSeconds(), refresh);
	}

	private static ApiException invalid() {
		return new ApiException(HttpStatus.UNAUTHORIZED, "REFRESH_INVALID", "Your session has ended. Please sign in again.");
	}

	static String sha256(String value) {
		try {
			byte[] d = MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8));
			return HexFormat.of().formatHex(d);
		}
		catch (NoSuchAlgorithmException e) {
			throw new IllegalStateException(e);
		}
	}

}
