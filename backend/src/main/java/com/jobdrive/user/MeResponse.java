package com.jobdrive.user;

import java.util.UUID;

/** The signed-in user as the app sees it. Profile fields join in step 1.3. */
public record MeResponse(UUID id, Role role, String phone, String email) {

	public static MeResponse of(User u) {
		return new MeResponse(u.getId(), u.getRole(), u.getPhone(), u.getEmail());
	}

}
