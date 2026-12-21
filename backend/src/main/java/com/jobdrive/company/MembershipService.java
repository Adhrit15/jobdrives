package com.jobdrive.company;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.auth.token.TokenService;
import com.jobdrive.common.ApiException;
import com.jobdrive.notify.NotificationService;
import com.jobdrive.user.MeResponse.Membership;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;
import com.jobdrive.user.UserRepository;

/**
 * Who recruits for which company (D-72). A recruiter registers a new company (the JobDrives team
 * approves it, and the founder becomes its admin) or asks to join an approved one (one of its
 * admins approves). Every step is audited and the people who must act are notified in the app.
 */
@Service
public class MembershipService {

	private final CompanyRepository companies;
	private final RecruiterProfileRepository profiles;
	private final UserRepository users;
	private final NotificationService notifications;
	private final TokenService tokens;
	private final AuditService audit;
	private final StaffAccess access;
	private final JdbcClient jdbc;
	private final Clock clock;

	MembershipService(CompanyRepository companies, RecruiterProfileRepository profiles, UserRepository users,
			NotificationService notifications, TokenService tokens, AuditService audit, StaffAccess access,
			JdbcClient jdbc, Clock clock) {
		this.companies = companies;
		this.profiles = profiles;
		this.users = users;
		this.notifications = notifications;
		this.tokens = tokens;
		this.audit = audit;
		this.access = access;
		this.jdbc = jdbc;
		this.clock = clock;
	}

	public record DirectoryEntry(UUID id, String name, String website) {
	}

	public record Member(UUID userId, String name, String email, String jobTitle, String status, boolean companyAdmin,
			Instant requestedAt, Instant lastLoginAt) {
	}

	public record Team(UUID companyId, String companyName, String website, String approval, List<Member> members) {
	}

	/** Approved, active companies a recruiter can ask to join. */
	@Transactional(readOnly = true)
	public List<DirectoryEntry> directory(String q) {
		String like = "%" + (q == null ? "" : q.strip().toLowerCase().replace("%", "").replace("_", "")) + "%";
		return jdbc.sql("""
				select id, name, website from companies
				where approval = 'APPROVED' and active and lower(name) like :q
				order by lower(name) limit 20
				""").param("q", like).query(DirectoryEntry.class).list();
	}

	@Transactional
	public Membership register(UUID userId, String rawName, String rawWebsite, String displayName, String jobTitle) {
		User user = recruiter(userId);
		ensureNoActiveMembership(userId);
		String name = AdminService.cleanName(rawName);
		if (companies.existsBySlug(Company.slugify(name))) {
			throw new ApiException(HttpStatus.CONFLICT, "COMPANY_EXISTS",
					"\"" + name + "\" is already on JobDrives. Ask to join it instead.");
		}
		Instant now = clock.instant();
		boolean platformAdmin = user.getRole() == Role.ADMIN;
		Company c = companies.saveAndFlush(Company.registered(name, website(rawWebsite), userId, platformAdmin, now));
		saveProfile(userId, c.getId(), person(displayName, user), jobTitle, true, now);
		Actor actor = actor(user);
		audit.record(actor, "COMPANY_REGISTERED", "COMPANY", c.getId(), null, c.auditView());
		if (!platformAdmin) {
			for (UUID admin : platformAdmins()) {
				notifications.notify(admin, "COMPANY_REQUEST", "New company to approve",
						person(displayName, user) + " registered " + name + ". Approve it in the admin console.", null, null);
			}
		}
		return access.membership(userId);
	}

	@Transactional
	public Membership join(UUID userId, UUID companyId, String displayName, String jobTitle) {
		User user = recruiter(userId);
		ensureNoActiveMembership(userId);
		Company c = companies.findById(companyId).filter(x -> x.isApproved() && x.isActive())
			.orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "COMPANY_NOT_FOUND", "That company isn't on JobDrives."));
		Instant now = clock.instant();
		String person = person(displayName, user);
		saveProfile(userId, companyId, person, jobTitle, false, now);
		audit.record(actor(user), "JOIN_REQUESTED", "USER", userId, null,
				Map.of("companyId", companyId.toString(), "companyName", c.getName()));
		List<UUID> approvers = companyAdmins(companyId);
		if (approvers.isEmpty()) {
			approvers = platformAdmins();
		}
		for (UUID a : approvers) {
			notifications.notify(a, "JOIN_REQUEST", "Recruiter wants to join " + c.getName(),
					person + (StringUtils.hasText(jobTitle) ? " (" + jobTitle.strip() + ")" : "") + ", " + user.getEmail()
							+ ", asked to recruit for " + c.getName() + ". Approve or decline in Team.",
					null, null);
		}
		return access.membership(userId);
	}

	/** Withdraws a request that hasn't been answered yet. */
	@Transactional
	public Membership cancelRequest(UUID userId) {
		profiles.findById(userId).filter(p -> "PENDING".equals(p.getStatus())).ifPresent(p -> {
			profiles.delete(p);
			audit.record(new Actor(userId, "RECRUITER"), "JOIN_CANCELLED", "USER", userId, null, Map.of());
		});
		profiles.flush();
		return access.membership(userId);
	}

	@Transactional(readOnly = true)
	public Team team(UUID actorId) {
		Company c = managedCompany(actorId);
		List<Member> members = jdbc.sql("""
				select r.user_id, r.display_name as name, u.email, r.job_title, r.status, r.company_admin,
				       r.created_at as requested_at, u.last_login_at
				from recruiter_profiles r join users u on u.id = r.user_id
				where r.company_id = :c and r.status in ('PENDING', 'ACTIVE')
				order by (r.status = 'PENDING') desc, r.company_admin desc, lower(r.display_name)
				""").param("c", c.getId()).query(Member.class).list();
		return new Team(c.getId(), c.getName(), c.getWebsite(), c.getApproval(), members);
	}

	@Transactional
	public Team updateCompany(UUID actorId, String rawWebsite) {
		Company c = managedCompany(actorId);
		Map<String, Object> before = c.auditView();
		c.setWebsite(website(rawWebsite), clock.instant());
		companies.flush();
		audit.record(actor(users.findById(actorId).orElseThrow()), "COMPANY_UPDATED", "COMPANY", c.getId(), before,
				c.auditView());
		return team(actorId);
	}

	public enum Decision {
		APPROVE, REJECT, REMOVE, MAKE_ADMIN, REVOKE_ADMIN
	}

	/** A company admin (or the platform admin) acts on a member or a request. */
	@Transactional
	public Member decide(UUID actorId, UUID memberId, Decision decision) {
		User actorUser = users.findById(actorId).orElseThrow();
		RecruiterProfile p = profiles.findById(memberId).orElseThrow(DirNotFound::member);
		boolean platformAdmin = actorUser.getRole() == Role.ADMIN;
		if (!platformAdmin) {
			Membership mine = access.membership(actorId);
			if (!mine.canRecruit() || !mine.companyAdmin() || !p.getCompanyId().equals(mine.companyId())) {
				throw DirNotFound.member();
			}
		}
		if (memberId.equals(actorId) && decision != Decision.MAKE_ADMIN) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "NOT_YOURSELF", "Ask another admin of your company to do that.");
		}
		Company c = companies.findById(p.getCompanyId()).orElseThrow();
		Instant now = clock.instant();
		String before = p.getStatus();
		switch (decision) {
			case APPROVE -> {
				requireStatus(p, "PENDING");
				p.decide("ACTIVE", actorId, now);
				notifications.notify(memberId, "MEMBERSHIP_APPROVED", "You're in: " + c.getName(),
						"Your request to recruit for " + c.getName() + " was approved. You can create drives now.", null, null);
			}
			case REJECT -> {
				requireStatus(p, "PENDING");
				p.decide("REJECTED", actorId, now);
				notifications.notify(memberId, "MEMBERSHIP_REJECTED", "Request declined",
						c.getName() + " declined your request to join. You can ask another company, or register yours.",
						null, null);
			}
			case REMOVE -> {
				requireStatus(p, "ACTIVE");
				p.decide("REMOVED", actorId, now);
				tokens.revokeAll(memberId);
			}
			case MAKE_ADMIN -> {
				requireStatus(p, "ACTIVE");
				p.setCompanyAdmin(true);
			}
			case REVOKE_ADMIN -> {
				requireStatus(p, "ACTIVE");
				if (companyAdmins(c.getId()).size() <= 1) {
					throw new ApiException(HttpStatus.CONFLICT, "LAST_ADMIN", "A company needs at least one admin.");
				}
				p.setCompanyAdmin(false);
			}
		}
		profiles.flush();
		audit.record(actor(actorUser), "MEMBER_" + decision.name(), "USER", memberId, Map.of("status", before),
				Map.of("status", p.getStatus(), "companyAdmin", p.isCompanyAdmin(), "companyId", c.getId().toString()));
		User member = users.findById(memberId).orElseThrow();
		return new Member(memberId, p.getDisplayName(), member.getEmail(), p.getJobTitle(), p.getStatus(),
				p.isCompanyAdmin(), null, member.getLastLoginAt());
	}

	/** The platform admin approves or rejects a registered company (D-72). */
	@Transactional
	public void decideCompany(Actor actor, UUID companyId, boolean approve) {
		Company c = companies.findById(companyId).orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND,
				"NOT_FOUND", "Company not found."));
		if (!"PENDING".equals(c.getApproval())) {
			throw new ApiException(HttpStatus.CONFLICT, "ALREADY_DECIDED", "This company was already " +
					c.getApproval().toLowerCase() + ".");
		}
		Map<String, Object> before = c.auditView();
		c.decide(approve, clock.instant());
		companies.flush();
		audit.record(actor, approve ? "COMPANY_APPROVED" : "COMPANY_REJECTED", "COMPANY", companyId, before,
				c.auditView());
		if (c.getCreatedBy() != null) {
			notifications.notify(c.getCreatedBy(), approve ? "COMPANY_APPROVED" : "COMPANY_REJECTED",
					approve ? c.getName() + " is approved" : c.getName() + " wasn't approved",
					approve ? "You can create drives now, and approve colleagues who ask to join."
							: "The JobDrives team couldn't verify this company. Reply to them, or join an existing company.",
					null, null);
		}
	}

	// ---------- helpers ----------

	private void saveProfile(UUID userId, UUID companyId, String name, String jobTitle, boolean founder, Instant now) {
		String title = StringUtils.hasText(jobTitle) ? truncate(jobTitle.strip(), 80) : null;
		profiles.findById(userId).ifPresentOrElse(p -> p.reapply(companyId, name, title, founder, now),
				() -> profiles.save(RecruiterProfile.requested(userId, companyId, name, title, founder, now)));
		profiles.flush();
	}

	private void ensureNoActiveMembership(UUID userId) {
		Membership m = access.membership(userId);
		if ("ACTIVE".equals(m.status()) || "PENDING".equals(m.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "ALREADY_MEMBER", "PENDING".equals(m.status())
					? "You already asked to join " + m.companyName() + ". Cancel that request first."
					: "You already recruit for " + m.companyName() + ".");
		}
	}

	private Company managedCompany(UUID actorId) {
		Membership m = access.membership(actorId);
		if (!m.canRecruit() || !m.companyAdmin()) {
			throw new ApiException(HttpStatus.FORBIDDEN, "NOT_COMPANY_ADMIN", "Only your company's admins can do this.");
		}
		return companies.findById(m.companyId()).orElseThrow();
	}

	private List<UUID> companyAdmins(UUID companyId) {
		return jdbc.sql("""
				select user_id from recruiter_profiles
				where company_id = :c and status = 'ACTIVE' and company_admin
				""").param("c", companyId).query(UUID.class).list();
	}

	private List<UUID> platformAdmins() {
		return new ArrayList<>(jdbc.sql("select id from users where role = 'ADMIN' and status = 'ACTIVE'")
			.query(UUID.class).list());
	}

	private User recruiter(UUID userId) {
		User u = users.findById(userId).orElseThrow();
		if (u.getRole() == Role.SEEKER) {
			throw new ApiException(HttpStatus.FORBIDDEN, "NOT_A_RECRUITER", "Recruiters only.");
		}
		return u;
	}

	private static void requireStatus(RecruiterProfile p, String status) {
		if (!status.equals(p.getStatus())) {
			throw new ApiException(HttpStatus.CONFLICT, "STATUS_CHANGED", "This request was already answered.");
		}
	}

	private static String person(String displayName, User user) {
		String n = displayName == null ? "" : displayName.strip().replaceAll("\\s+", " ");
		if (n.isEmpty()) {
			n = user.getDisplayName() == null ? "" : user.getDisplayName();
		}
		if (n.isEmpty()) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "NAME_REQUIRED", "Enter your name.");
		}
		return truncate(n, 80);
	}

	/** Accepts "mybitsolutions.com" or a full https:// address; anything else is refused. */
	static String website(String raw) {
		if (!StringUtils.hasText(raw)) {
			return null;
		}
		String w = raw.strip();
		if (!w.matches("(?i)^https?://.*")) {
			w = "https://" + w;
		}
		if (w.length() > 200 || !w.matches("(?i)^https?://[a-z0-9.-]+\\.[a-z]{2,}(/\\S*)?$")) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "WEBSITE_INVALID", "Enter the company website, e.g. example.com.");
		}
		return w;
	}

	private static String truncate(String s, int max) {
		return s.length() > max ? s.substring(0, max) : s;
	}

	private static Actor actor(User u) {
		return new Actor(u.getId(), u.getRole().name());
	}

	private static final class DirNotFound {

		static ApiException member() {
			return new ApiException(HttpStatus.NOT_FOUND, "MEMBER_NOT_FOUND", "That person isn't in your company.");
		}

	}

}
