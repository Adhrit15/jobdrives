package com.jobdrive.company;

import java.time.Clock;
import java.time.Instant;
import java.util.Locale;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import com.jobdrive.audit.AuditService;
import com.jobdrive.config.AuthProperties;
import com.jobdrive.user.Role;
import com.jobdrive.user.User;
import com.jobdrive.user.UserRepository;

/**
 * The platform owner's own company (D-77): with BOOTSTRAP_COMPANY_NAME set, the bootstrap admin
 * gets an approved company of that name and becomes its admin, so they can run drives and approve
 * colleagues who ask to join. Runs after {@code BootstrapAdmin}; does nothing once done.
 */
@Component
@Order(1)
class CompanyBootstrap implements ApplicationRunner {

	private static final Logger log = LoggerFactory.getLogger(CompanyBootstrap.class);

	private final AuthProperties.Bootstrap config;
	private final UserRepository users;
	private final CompanyRepository companies;
	private final RecruiterProfileRepository profiles;
	private final AuditService audit;
	private final Clock clock;

	CompanyBootstrap(AuthProperties props, UserRepository users, CompanyRepository companies,
			RecruiterProfileRepository profiles, AuditService audit, Clock clock) {
		this.config = props.bootstrapAdmin();
		this.users = users;
		this.companies = companies;
		this.profiles = profiles;
		this.audit = audit;
		this.clock = clock;
	}

	@Override
	@Transactional
	public void run(ApplicationArguments args) {
		if (!StringUtils.hasText(config.companyName()) || !StringUtils.hasText(config.email())) {
			return;
		}
		User admin = users.findByEmail(config.email().strip().toLowerCase(Locale.ROOT))
			.filter(u -> u.getRole() == Role.ADMIN)
			.orElse(null);
		if (admin == null || profiles.existsById(admin.getId())) {
			return;
		}
		Instant now = clock.instant();
		String name = AdminService.cleanName(config.companyName());
		Company company = companies.findAll().stream()
			.filter(c -> c.getSlug().equals(Company.slugify(name)))
			.findFirst()
			.orElseGet(() -> {
				Company c = companies.saveAndFlush(Company.registered(name,
						MembershipService.website(config.companyWebsite()), admin.getId(), true, now));
				audit.record(AuditService.Actor.SYSTEM, "COMPANY_CREATED", "COMPANY", c.getId(), null, c.auditView());
				return c;
			});
		String person = StringUtils.hasText(config.name()) ? config.name().strip() : "Admin";
		profiles.saveAndFlush(RecruiterProfile.requested(admin.getId(), company.getId(), person, "Founder", true, now));
		audit.record(AuditService.Actor.SYSTEM, "MEMBER_BOOTSTRAPPED", "USER", admin.getId(), null,
				Map.of("companyId", company.getId().toString(), "companyAdmin", true));
		log.info("Bootstrap admin {} is now admin of company {}", admin.getId(), company.getId());
	}

}
