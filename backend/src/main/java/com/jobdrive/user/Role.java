package com.jobdrive.user;

public enum Role {
	SEEKER, RECRUITER, ADMIN;

	public boolean isStaff() {
		return this != SEEKER;
	}
}
