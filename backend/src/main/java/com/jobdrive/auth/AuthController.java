package com.jobdrive.auth;

import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.user.MeResponse;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Public sign-in endpoints. See docs/api.md#auth. */
@RestController
@RequestMapping("/api/v1/auth")
class AuthController {

	private final AuthService auth;

	AuthController(AuthService auth) {
		this.auth = auth;
	}

	record OtpRequest(@NotBlank(message = "Enter your mobile number or email") @Size(max = 254) String destination) {
	}

	record OtpVerify(@NotNull UUID challengeId,
			@NotBlank(message = "Enter the 6-digit code")
			@Pattern(regexp = "^\\s*\\d{6}\\s*$", message = "The code has 6 digits") String code) {
	}

	record StaffLogin(@NotBlank(message = "Enter your email") @Size(max = 254) String email,
			@NotBlank(message = "Enter your password") @Size(max = 200) String password) {
	}

	record RefreshRequest(@NotBlank @Size(max = 200) String refreshToken) {
	}

	record SessionResponse(String accessToken, long expiresIn, String refreshToken, MeResponse user) {
		static SessionResponse of(AuthService.SignedIn s) {
			return new SessionResponse(s.tokens().accessToken(), s.tokens().accessTokenExpiresIn(),
					s.tokens().refreshToken(), MeResponse.of(s.user()));
		}
	}

	@PostMapping("/otp/request")
	@ResponseStatus(HttpStatus.ACCEPTED)
	AuthService.OtpRequested requestOtp(@Valid @RequestBody OtpRequest body, HttpServletRequest req) {
		return auth.requestOtp(body.destination(), req.getRemoteAddr());
	}

	@PostMapping("/otp/verify")
	SessionResponse verifyOtp(@Valid @RequestBody OtpVerify body, HttpServletRequest req) {
		return SessionResponse.of(auth.verifyOtp(body.challengeId(), body.code(), req.getRemoteAddr()));
	}

	@PostMapping("/login")
	SessionResponse staffLogin(@Valid @RequestBody StaffLogin body, HttpServletRequest req) {
		return SessionResponse.of(auth.staffLogin(body.email(), body.password(), req.getRemoteAddr()));
	}

	@PostMapping("/refresh")
	SessionResponse refresh(@Valid @RequestBody RefreshRequest body) {
		return SessionResponse.of(auth.refresh(body.refreshToken()));
	}

	@PostMapping("/logout")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void logout(@Valid @RequestBody RefreshRequest body) {
		auth.logout(body.refreshToken());
	}

}
