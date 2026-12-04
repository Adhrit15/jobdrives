package com.jobdrive.auth.token;

/** What the client stores: a short-lived JWT plus an opaque, rotating refresh token. */
public record TokenPair(String accessToken, long accessTokenExpiresIn, String refreshToken) {
}
