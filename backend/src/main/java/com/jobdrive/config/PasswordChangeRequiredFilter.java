package com.jobdrive.config;

import java.io.IOException;
import java.nio.charset.StandardCharsets;

import org.springframework.http.MediaType;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;
import org.springframework.web.filter.OncePerRequestFilter;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

/**
 * While a staff member still has a temporary password, their token only reaches /me, the
 * password change endpoint and the auth endpoints. Everything else gets 403
 * PASSWORD_CHANGE_REQUIRED, so the app can't be used around the forced change.
 */
class PasswordChangeRequiredFilter extends OncePerRequestFilter {

	private static final String BODY = """
			{"status":403,"code":"PASSWORD_CHANGE_REQUIRED","detail":"Set a new password before continuing."}""";

	@Override
	protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
			throws ServletException, IOException {
		Authentication auth = SecurityContextHolder.getContext().getAuthentication();
		if (auth instanceof JwtAuthenticationToken jwt
				&& Boolean.TRUE.equals(jwt.getToken().getClaimAsBoolean(SecurityConfig.PASSWORD_CHANGE_CLAIM))
				&& !allowed(request)) {
			response.setStatus(HttpServletResponse.SC_FORBIDDEN);
			response.setContentType(MediaType.APPLICATION_PROBLEM_JSON_VALUE);
			response.getOutputStream().write(BODY.getBytes(StandardCharsets.UTF_8));
			return;
		}
		chain.doFilter(request, response);
	}

	private static boolean allowed(HttpServletRequest request) {
		String path = request.getRequestURI().substring(request.getContextPath().length());
		return path.equals("/api/v1/me") || path.equals("/api/v1/me/password") || path.startsWith("/api/v1/auth/");
	}

}
