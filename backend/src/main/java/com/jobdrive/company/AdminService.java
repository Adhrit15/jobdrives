package com.jobdrive.company;

import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.auth.otp.Channel;
import com.jobdrive.auth.otp.Destination;
import com.jobdrive.auth.token.TokenService;
import com.jobdrive.common.ApiException;
import com.jobdrive.user.PasswordPolicy;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;
import com.jobdrive.user.UserRepository;
import com.jobdrive.user.UserStatus;

/**
 * Admin tools: companies and recruiter accounts. Every change writes an audit entry in the
 * same transaction. Temporary passwords are returned once and never stored or audited.
 */
@Service
public class AdminService {

	private static final Logger log = LoggerFactory.getLogger(AdminService.class);

	private final CompanyRepository companies;
	private final RecruiterProfileRepository recruiters;
	private final UserRepository users;
	private final PasswordEncoder passwords;
	private final TokenService tokens;
	private final AuditService audit;
	private final Clock clock;

	AdminService(CompanyRepository companies, RecruiterProfileRepository recruiters, UserRepository users,
			PasswordEncoder passwords, TokenService tokens, AuditService audit, Clock clock) {
		this.companies = companies;
		this.recruiters = recruiters;
		this.users = users;
		this.passwords = passwords;
		this.tokens = tokens;
		this.audit = audit;
		this.clock = clock;
	}

	// ---------- companies ----------

	@Transactional(readOnly = true)
	public List<CompanyView> listCompanies() {
		return companies.findAllWithRecruiterCounts().stream()
			.map(row -> CompanyView.of((Company) row[0], (Long) row[1]))
			.toList();
	}

	@Transactional
	public CompanyView createCompany(Actor actor, String rawName) {
		String name = cleanName(rawName);
		String slug = Company.slugify(name);
		if (companies.existsBySlug(slug)) {
			throw companyExists(name);
		}
		Company c = companies.saveAndFlush(new Company(name, clock.instant()));
		audit.record(actor, "COMPANY_CREATED", "COMPANY", c.getId(), null, c.auditView());
		return CompanyView.of(c, 0);
	}

	@Transactional
	public CompanyView updateCompany(Actor actor, UUID id, String newName, Boolean active) {
		Company c = companies.findById(id).orElseThrow(() -> notFound("Company"));
		Map<String, Object> before = c.auditView();
		Instant now = clock.instant();
		if (newName != null) {
			String name = cleanName(newName);
			if (companies.existsBySlugAndIdNot(Company.slugify(name), id)) {
				throw companyExists(name);
			}
			c.rename(name, now);
		}
		if (active != null && active != c.isActive()) {
			c.setActive(active, now);
			if (!active) {
				// Signing in is blocked for the whole company; also end live sessions now.
				recruiters.findViewsByCompany(id).forEach(r -> tokens.revokeAll(r.id()));
			}
		}
		companies.flush();
		audit.record(actor, "COMPANY_UPDATED", "COMPANY", id, before, c.auditView());
		return listCompanies().stream().filter(v -> v.id().equals(id)).findFirst().orElseThrow();
	}

	// ---------- recruiters ----------

	public record CreatedRecruiter(RecruiterView recruiter, String temporaryPassword) {
	}

	@Transactional(readOnly = true)
	public List<RecruiterView> listRecruiters(UUID companyId) {
		return companyId == null ? recruiters.findAllViews() : recruiters.findViewsByCompany(companyId);
	}

	@Transactional
	public CreatedRecruiter createRecruiter(Actor actor, UUID companyId, String rawDisplayName, String rawEmail) {
		Company company = companies.findById(companyId).orElseThrow(() -> notFound("Company"));
		if (!company.isActive()) {
			throw new ApiException(HttpStatus.CONFLICT, "COMPANY_INACTIVE",
					"This company is deactivated. Reactivate it before adding recruiters.");
		}
		String email = Destination.parse(rawEmail)
			.filter(d -> d.channel() == Channel.EMAIL)
			.map(Destination::value)
			.orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, "EMAIL_INVALID", "Enter a valid email address."));
		if (users.findByEmail(email).isPresent()) {
			throw new ApiException(HttpStatus.CONFLICT, "EMAIL_IN_USE", "An account with this email already exists.");
		}
		String displayName = cleanName(rawDisplayName);
		String temporary = PasswordPolicy.temporary();
		Instant now = clock.instant();

		String hash = passwords.encode(temporary);
		User user = User.staff(Role.RECRUITER, email, hash, now);
		user.setTemporaryPassword(hash, now); // marks it as must-change
		users.save(user);
		recruiters.save(new RecruiterProfile(user.getId(), companyId, displayName, actor.id(), now));
		users.flush();

		audit.record(actor, "RECRUITER_CREATED", "USER", user.getId(), null, Map.of("email", email,
				"displayName", displayName, "companyId", companyId.toString(), "companyName", company.getName()));
		log.info("Recruiter {} created for company {}", user.getId(), companyId);
		return new CreatedRecruiter(recruiters.findView(user.getId()), temporary);
	}

	@Transactional
	public RecruiterView setRecruiterStatus(Actor actor, UUID userId, UserStatus status) {
		if (status == UserStatus.DELETED) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "STATUS_INVALID", "Use ACTIVE or DISABLED.");
		}
		User user = recruiterUser(userId);
		UserStatus before = user.getStatus();
		if (before != status) {
			user.setStatus(status, clock.instant());
			if (status == UserStatus.DISABLED) {
				tokens.revokeAll(userId);
			}
			users.flush();
			audit.record(actor, status == UserStatus.DISABLED ? "RECRUITER_DISABLED" : "RECRUITER_ENABLED", "USER",
					userId, Map.of("status", before.name()), Map.of("status", status.name()));
		}
		return recruiters.findView(userId);
	}

	@Transactional
	public CreatedRecruiter resetRecruiterPassword(Actor actor, UUID userId) {
		User user = recruiterUser(userId);
		String temporary = PasswordPolicy.temporary();
		user.setTemporaryPassword(passwords.encode(temporary), clock.instant());
		tokens.revokeAll(userId);
		users.flush();
		audit.record(actor, "RECRUITER_PASSWORD_RESET", "USER", userId, null, Map.of("mustChangePassword", true));
		return new CreatedRecruiter(recruiters.findView(userId), temporary);
	}

	// ---------- helpers ----------

	private User recruiterUser(UUID userId) {
		return users.findById(userId)
			.filter(u -> u.getRole() == Role.RECRUITER)
			.orElseThrow(() -> notFound("Recruiter"));
	}

	private static String cleanName(String raw) {
		String name = raw == null ? "" : raw.strip().replaceAll("\\s+", " ");
		if (name.isEmpty() || Company.slugify(name).isEmpty()) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "NAME_INVALID", "Enter a name with at least one letter or digit.");
		}
		if (name.length() > 80) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "NAME_INVALID", "Keep the name under 80 characters.");
		}
		return name;
	}

	private static ApiException companyExists(String name) {
		return new ApiException(HttpStatus.CONFLICT, "COMPANY_EXISTS",
				"A company named \"" + name + "\" (or very similar) already exists.");
	}

	private static ApiException notFound(String what) {
		return new ApiException(HttpStatus.NOT_FOUND, "NOT_FOUND", what + " not found.");
	}

}
