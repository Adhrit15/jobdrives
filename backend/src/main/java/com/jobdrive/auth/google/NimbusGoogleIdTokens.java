package com.jobdrive.auth.google;

import java.util.List;
import java.util.Set;

import org.springframework.http.HttpStatus;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtClaimValidator;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.jwt.JwtValidators;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.stereotype.Component;

import com.jobdrive.common.ApiException;
import com.jobdrive.config.PlatformProperties;

/**
 * Verifies Google ID tokens with Google's published keys, using the JWT support Spring Security
 * already has: signature, expiry, issuer and that the audience is our OAuth client.
 */
@Component
class NimbusGoogleIdTokens implements GoogleIdTokens {

	private static final String CERTS = "https://www.googleapis.com/oauth2/v3/certs";
	private static final Set<String> ISSUERS = Set.of("accounts.google.com", "https://accounts.google.com");

	private final PlatformProperties.Google google;
	private volatile NimbusJwtDecoder decoder;

	NimbusGoogleIdTokens(PlatformProperties props) {
		this.google = props.google();
	}

	@Override
	public GoogleIdentity verify(String idToken) {
		if (!google.signInEnabled()) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "GOOGLE_UNAVAILABLE",
					"Google sign-in isn't set up on this site yet. Use your email and password.");
		}
		try {
			Jwt jwt = decoder().decode(idToken);
			Object verified = jwt.getClaims().get("email_verified");
			return new GoogleIdentity(jwt.getSubject(), jwt.getClaimAsString("email"),
					Boolean.TRUE.equals(verified) || "true".equals(verified), jwt.getClaimAsString("name"));
		}
		catch (JwtException e) {
			throw new ApiException(HttpStatus.UNAUTHORIZED, "GOOGLE_TOKEN_INVALID",
					"Google sign-in didn't work. Please try again.");
		}
	}

	private NimbusJwtDecoder decoder() {
		NimbusJwtDecoder d = decoder;
		if (d == null) {
			d = NimbusJwtDecoder.withJwkSetUri(CERTS).build();
			d.setJwtValidator(new DelegatingOAuth2TokenValidator<>(JwtValidators.createDefault(),
					new JwtClaimValidator<Object>("iss", iss -> iss != null && ISSUERS.contains(iss.toString())),
					new JwtClaimValidator<List<String>>("aud", aud -> aud != null && aud.contains(google.clientId()))));
			decoder = d;
		}
		return d;
	}

}
