package com.jobdrive.auth;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * Deletes sign-in tokens and email codes a week after they expired (D-83). Revoked tokens stay
 * until then, because a stolen token is recognised by its reuse.
 */
@Component
public class ExpiredRecordsCleanup {

	private static final Logger log = LoggerFactory.getLogger(ExpiredRecordsCleanup.class);
	private static final Duration KEEP = Duration.ofDays(7);

	private final JdbcClient jdbc;
	private final Clock clock;

	ExpiredRecordsCleanup(JdbcClient jdbc, Clock clock) {
		this.jdbc = jdbc;
		this.clock = clock;
	}

	/** Shortly after start-up and twice a day: a free server that sleeps would miss a fixed hour. */
	@Scheduled(initialDelayString = "3m", fixedDelayString = "12h")
	public int run() {
		Timestamp before = Timestamp.from(clock.instant().minus(KEEP));
		int n = jdbc.sql("delete from refresh_tokens where expires_at < :t").param("t", before).update()
				+ jdbc.sql("delete from otp_challenges where expires_at < :t").param("t", before).update();
		if (n > 0) {
			log.info("Clean-up: deleted {} expired sign-in records", n);
		}
		return n;
	}

}
