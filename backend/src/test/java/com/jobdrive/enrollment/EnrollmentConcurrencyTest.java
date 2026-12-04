package com.jobdrive.enrollment;

import static org.assertj.core.api.Assertions.assertThat;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

import com.jobdrive.common.ApiException;
import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/** Acceptance criterion 3: 150 simultaneous enrollments against a cap of 100. */
class EnrollmentConcurrencyTest extends IntegrationTest {

	@Autowired
	EnrollmentService enrollments;

	@Autowired
	JdbcTemplate jdbc;

	/** Seekers are written straight to the database: the race, not sign-up, is under test. */
	private UUID seeker() {
		UUID id = UUID.randomUUID();
		Timestamp now = Timestamp.from(Instant.now());
		jdbc.update("insert into users (id, role, phone, status, created_at, updated_at) values (?, 'SEEKER', ?, 'ACTIVE', ?, ?)",
				id, "+91" + randomMobile(), now, now);
		jdbc.update("""
				insert into seeker_profiles (user_id, full_name, degree_code, branch_code, batch_year, aggregate_pct,
				                             city_code, experience_months, created_at, updated_at)
				values (?, 'Load Tester', 'BTECH', 'CSE', 2025, 75, 'PUNE', 0, ?, ?)
				""", id, now, now);
		jdbc.update("""
				insert into cv_documents (id, seeker_id, storage_key, file_name, mime, size_bytes, sha256, extracted_text,
				                          taxonomy_version, consent_at, consent_version, uploaded_at, retention_until)
				values (?, ?, 'cvs/x', 'cv.pdf', 'application/pdf', 100, 'x', 'java sql', 'v1', ?, 'cv-consent-v1', ?, ?)
				""", UUID.randomUUID(), id, now, now, Timestamp.from(Instant.now().plusSeconds(86400)));
		return id;
	}

	@Test
	void exactlyTheCapIsAcceptedAndTheDriveCloses() throws Exception {
		Fixtures fx = new Fixtures(this);
		String json = fx.openDrive(fx.recruiter(), "enrollmentCap", 100);
		UUID drive = UUID.fromString(Api.read(json, "$.id"));
		UUID role = UUID.fromString(Api.read(json, "$.roles[1].id")); // Technical Support: no degree rule

		List<UUID> seekers = new ArrayList<>();
		for (int i = 0; i < 150; i++) {
			seekers.add(seeker());
		}

		ExecutorService pool = Executors.newFixedThreadPool(50);
		CountDownLatch start = new CountDownLatch(1);
		List<Future<String>> results = new ArrayList<>();
		for (UUID s : seekers) {
			results.add(pool.submit(() -> {
				start.await();
				try {
					enrollments.enroll(s, drive, role);
					return "OK";
				}
				catch (ApiException e) {
					return e.getCode();
				}
			}));
		}
		start.countDown();
		pool.shutdown();
		assertThat(pool.awaitTermination(2, TimeUnit.MINUTES)).isTrue();

		List<String> outcomes = new ArrayList<>();
		for (Future<String> f : results) {
			outcomes.add(f.get());
		}
		assertThat(outcomes.stream().filter("OK"::equals).count()).isEqualTo(100);
		assertThat(outcomes.stream().filter(o -> !o.equals("OK")))
			.allMatch(o -> o.equals("DRIVE_FULL") || o.equals("DRIVE_CLOSED"));
		assertThat(jdbc.queryForObject("select count(*) from enrollments where drive_id = ? and status = 'CONFIRMED'",
				Integer.class, drive)).isEqualTo(100);
		assertThat(jdbc.queryForMap("select status, close_reason, active_count from drives where id = ?", drive))
			.containsEntry("status", "CLOSED")
			.containsEntry("close_reason", "CAP_REACHED")
			.containsEntry("active_count", 100);
	}

}
