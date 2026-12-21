package com.jobdrive.auth.google;

/** Checks a "Sign in with Google" ID token (D-71). Tests replace this with a fake. */
public interface GoogleIdTokens {

	record GoogleIdentity(String sub, String email, boolean emailVerified, String name) {
	}

	/** @throws com.jobdrive.common.ApiException GOOGLE_TOKEN_INVALID if the token isn't for this site */
	GoogleIdentity verify(String idToken);

}
