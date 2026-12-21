package com.jobdrive.company;

import java.util.Optional;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.ApiException;
import com.jobdrive.user.MeResponse.Membership;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;

/** Company-level checks for recruiters (D-72), applied at sign-in, on token refresh and on recruiter calls. */
@Service
public class StaffAccess {

	private final RecruiterProfileRepository recruiters;
	private final CompanyRepository companies;

	StaffAccess(RecruiterProfileRepository recruiters, CompanyRepository companies) {
		this.recruiters = recruiters;
		this.companies = companies;
	}

	/**
	 * Recruiters of a paused company can't sign in. Everyone else can: a recruiter still waiting
	 * for approval signs in to see where their request stands.
	 */
	@Transactional(readOnly = true)
	public void ensureCanSignIn(User user) {
		if (user.getRole() != Role.RECRUITER) {
			return;
		}
		boolean paused = recruiters.findById(user.getId())
			.filter(RecruiterProfile::isActive)
			.flatMap(p -> companies.findById(p.getCompanyId()))
			.map(c -> !c.isActive())
			.orElse(false);
		if (paused) {
			throw new ApiException(HttpStatus.FORBIDDEN, "COMPANY_INACTIVE",
					"Your company's access is paused. Contact the platform admin.");
		}
	}

	@Transactional(readOnly = true)
	public Membership membership(UUID userId) {
		return recruiters.findById(userId).map(p -> {
			Company c = companies.findById(p.getCompanyId()).orElseThrow();
			return new Membership(p.getStatus(), c.getId(), c.getName(), c.getApproval(), c.isActive(),
					p.isCompanyAdmin(), p.getJobTitle());
		}).orElse(Membership.NONE);
	}

	/** The company this user may recruit for, or 403 with what is still missing. */
	@Transactional(readOnly = true)
	public UUID activeCompanyOf(UUID userId) {
		Membership m = membership(userId);
		if (m.canRecruit()) {
			return m.companyId();
		}
		throw switch (m.status()) {
			case "NONE" -> new ApiException(HttpStatus.FORBIDDEN, "NO_COMPANY",
					"Register your company or ask to join one first.");
			case "PENDING" -> new ApiException(HttpStatus.FORBIDDEN, "MEMBERSHIP_PENDING",
					"Your request to join " + m.companyName() + " is waiting for its admin.");
			case "ACTIVE" -> "APPROVED".equals(m.companyApproval())
					? new ApiException(HttpStatus.FORBIDDEN, "COMPANY_INACTIVE",
							"Your company's access is paused. Contact the platform admin.")
					: new ApiException(HttpStatus.FORBIDDEN, "COMPANY_PENDING",
							m.companyName() + " is waiting for approval by the JobDrives team.");
			default -> new ApiException(HttpStatus.FORBIDDEN, "NOT_A_MEMBER",
					"You're not a recruiter of " + m.companyName() + " any more.");
		};
	}

	/** Recruiter's company details for /me; empty for other roles. */
	@Transactional(readOnly = true)
	public Optional<RecruiterView> recruiterView(UUID userId) {
		return Optional.ofNullable(recruiters.findView(userId));
	}

}
