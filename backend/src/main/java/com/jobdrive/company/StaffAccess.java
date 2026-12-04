package com.jobdrive.company;

import java.util.Optional;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.ApiException;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;

/** Company-level checks for recruiters, applied at sign-in and on every token refresh. */
@Service
public class StaffAccess {

	private final RecruiterProfileRepository recruiters;
	private final CompanyRepository companies;

	StaffAccess(RecruiterProfileRepository recruiters, CompanyRepository companies) {
		this.recruiters = recruiters;
		this.companies = companies;
	}

	@Transactional(readOnly = true)
	public void ensureCanSignIn(User user) {
		if (user.getRole() != Role.RECRUITER) {
			return;
		}
		boolean companyActive = recruiters.findById(user.getId())
			.flatMap(p -> companies.findById(p.getCompanyId()))
			.map(Company::isActive)
			.orElse(false);
		if (!companyActive) {
			throw new ApiException(HttpStatus.FORBIDDEN, "COMPANY_INACTIVE",
					"Your company's access is paused. Contact the platform admin.");
		}
	}

	/** Recruiter's company details for /me; empty for other roles. */
	@Transactional(readOnly = true)
	public Optional<RecruiterView> recruiterView(UUID userId) {
		return Optional.ofNullable(recruiters.findView(userId));
	}

}
