package com.jobdrive.user;

import java.time.Clock;
import java.util.Locale;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import com.jobdrive.audit.AuditService;
import com.jobdrive.config.AuthProperties;

/**
 * Creates the first ADMIN from BOOTSTRAP_ADMIN_EMAIL / BOOTSTRAP_ADMIN_PASSWORD when no admin
 * exists yet (D-16). There is no other way to create staff without an existing admin.
 */
@Component
@org.springframework.core.annotation.Order(0)
class BootstrapAdmin implements ApplicationRunner {

	private static final Logger log = LoggerFactory.getLogger(BootstrapAdmin.class);

	private final UserRepository users;
	private final PasswordEncoder passwords;
	private final AuthProperties.Bootstrap config;
	private final Clock clock;
	private final AuditService audit;

	BootstrapAdmin(UserRepository users, PasswordEncoder passwords, AuthProperties props, Clock clock,
			AuditService audit) {
		this.audit = audit;
		this.users = users;
		this.passwords = passwords;
		this.config = props.bootstrapAdmin();
		this.clock = clock;
	}

	@Override
	@Transactional
	public void run(ApplicationArguments args) {
		if (users.existsByRole(Role.ADMIN)) {
			return;
		}
		if (!StringUtils.hasText(config.email()) || !StringUtils.hasText(config.password())) {
			log.warn("No admin exists and BOOTSTRAP_ADMIN_EMAIL/PASSWORD are not set; nobody can create recruiters yet");
			return;
		}
		if (config.password().length() < PasswordPolicy.MIN_LENGTH) {
			throw new IllegalStateException("BOOTSTRAP_ADMIN_PASSWORD must be at least " + PasswordPolicy.MIN_LENGTH + " characters");
		}
		String email = config.email().strip().toLowerCase(Locale.ROOT);
		User admin = User.staff(Role.ADMIN, email, passwords.encode(config.password()), clock.instant());
		if (StringUtils.hasText(config.name())) {
			admin.setDisplayName(config.name().strip(), clock.instant());
		}
		admin = users.save(admin);
		audit.record(AuditService.Actor.SYSTEM, "ADMIN_BOOTSTRAPPED", "USER", admin.getId(), null,
				Map.of("email", email));
		log.info("Bootstrap admin created: {}", admin.getId());
	}

}
