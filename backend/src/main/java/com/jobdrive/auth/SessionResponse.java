package com.jobdrive.auth;

import com.jobdrive.user.MeResponse;

/** Returned by every endpoint that starts or renews a session. */
public record SessionResponse(String accessToken, long expiresIn, String refreshToken, MeResponse user) {
}
