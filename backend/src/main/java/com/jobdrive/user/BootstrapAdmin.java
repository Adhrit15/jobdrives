package com.jobdrive.user;

import java.time.Clock;
import java.util.Locale;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import com.jobdrive.config.AuthProperties;

/**
 * Creates the first ADMIN from BOOTSTRAP_ADMIN_EMAIL / BOOTSTRAP_ADMIN_PASSWORD when no admin
 * exists yet (D-16). There is no other way to create staff without an existing admin.
 */
@Component
class BootstrapAdmin implements ApplicationRunner {

	private static final Logger log = LoggerFactory.getLogger(BootstrapAdmin.class);
	static final int MIN_PASSWORD_LENGTH = 12;

	private final UserRepository users;
	private final PasswordEncoder passwords;
	private final AuthProperties.Bootstrap config;
	private final Clock clock;

	BootstrapAdmin(UserRepository users, PasswordEncoder passwords, AuthProperties props, Clock clock) {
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
		if (config.password().length() < MIN_PASSWORD_LENGTH) {
			throw new IllegalStateException("BOOTSTRAP_ADMIN_PASSWORD must be at least " + MIN_PASSWORD_LENGTH + " characters");
		}
		String email = config.email().strip().toLowerCase(Locale.ROOT);
		User admin = users.save(User.staff(Role.ADMIN, email, passwords.encode(config.password()), clock.instant()));
		log.info("Bootstrap admin created: {}", admin.getId());
	}

}
