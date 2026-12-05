package com.jobdrive.demo;

import java.io.ByteArrayOutputStream;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import com.jobdrive.audit.AuditService;
import com.jobdrive.auth.otp.Destination;
import com.jobdrive.cv.CvService;
import com.jobdrive.seeker.ProfileRequest;
import com.jobdrive.seeker.SeekerProfileService;
import com.jobdrive.slot.SlotService;
import com.jobdrive.user.User;
import com.jobdrive.user.UserService;

/**
 * Public demo data (D-68). Runs at every startup when {@code DEMO_MODE=true} and puts the demo
 * back the way it should be: the three demo accounts exist, are active and have the published
 * passwords, the demo company is active, and the demo drives are open with dates in the future.
 * Free hosting restarts the server often, so whatever testers change heals itself.
 * Nothing here touches the audit log except to add one entry saying the demo was reset.
 */
@Component
@ConditionalOnProperty(name = "jobdrive.demo.enabled", havingValue = "true")
@Order(Ordered.LOWEST_PRECEDENCE)
class DemoData implements ApplicationRunner {

	/** Published on the sign-in screen and in the README. Demo only. */
	static final String ADMIN_EMAIL = "admin@demo.example";
	static final String ADMIN_PASSWORD = "Demo-Admin-2026";
	static final String RECRUITER_EMAIL = "recruiter@demo.example";
	static final String RECRUITER_PASSWORD = "Demo-Recruiter-2026";
	static final String SEEKER_EMAIL = "seeker@demo.example";

	private static final Logger log = LoggerFactory.getLogger(DemoData.class);

	private static final String COMPANY = "00000000-0000-4000-8000-00000000c001";
	private static final String ADMIN = "00000000-0000-4000-8000-00000000a000";
	private static final String RECRUITER = "00000000-0000-4000-8000-00000000a001";

	private static final List<String> DRIVES = List.of("00000000-0000-4000-8000-00000000d001",
			"00000000-0000-4000-8000-00000000d002", "00000000-0000-4000-8000-00000000d003");

	private final JdbcClient jdbc;
	private final PasswordEncoder passwords;
	private final TransactionTemplate tx;
	private final AuditService audit;
	private final UserService users;
	private final SeekerProfileService profiles;
	private final CvService cvs;
	private final SlotService slots;

	DemoData(JdbcClient jdbc, PasswordEncoder passwords, TransactionTemplate tx, AuditService audit,
			UserService users, SeekerProfileService profiles, CvService cvs, SlotService slots, Environment env) {
		if (Arrays.asList(env.getActiveProfiles()).contains("prod")) {
			throw new IllegalStateException("DEMO_MODE must not be used with the prod profile");
		}
		this.jdbc = jdbc;
		this.passwords = passwords;
		this.tx = tx;
		this.audit = audit;
		this.users = users;
		this.profiles = profiles;
		this.cvs = cvs;
		this.slots = slots;
	}

	@Override
	public void run(ApplicationArguments args) {
		log.warn("DEMO MODE is on: sign-in codes are shown in the app and demo accounts are public");
		tx.executeWithoutResult(s -> {
			staffAndDrives();
			for (String drive : DRIVES) {
				slots.rebuildIfStale(UUID.fromString(drive));
			}
			audit.record(AuditService.Actor.SYSTEM, "DEMO_DATA_RESET", "COMPANY", UUID.fromString(COMPANY), null,
					Map.of("accounts", List.of(ADMIN_EMAIL, RECRUITER_EMAIL, SEEKER_EMAIL)));
		});
		demoSeeker();
	}

	private void staffAndDrives() {
		for (String sql : SQL.split(";\\s*\\n")) {
			if (!sql.isBlank()) {
				jdbc.sql(sql).update();
			}
		}
		resetStaff(ADMIN, ADMIN_PASSWORD);
		resetStaff(RECRUITER, RECRUITER_PASSWORD);
	}

	private void resetStaff(String id, String password) {
		jdbc.sql("""
				UPDATE users SET password_hash = :h, status = 'ACTIVE', must_change_password = false, updated_at = now()
				WHERE id = cast(:id as uuid)""")
			.param("h", passwords.encode(password))
			.param("id", id)
			.update();
	}

	private void demoSeeker() {
		User seeker = users.signInSeeker(Destination.parse(SEEKER_EMAIL).orElseThrow());
		jdbc.sql("UPDATE users SET status = 'ACTIVE' WHERE id = :id").param("id", seeker.getId()).update();
		if (profiles.fullName(seeker.getId()).isEmpty()) {
			profiles.save(seeker.getId(), new ProfileRequest("Aarav Mehta", "BTECH", null, "CSE", null, 2025,
					new BigDecimal("78.40"), "BENGALURU", null, 0,
					"Final-year project: a library booking app with a Spring Boot API and a React front end."));
		}
		if (!cvs.hasCv(seeker.getId())) {
			cvs.upload(seeker.getId(), "Aarav_Mehta_CV.pdf", pdf(List.of(
					"Aarav Mehta - B.Tech Computer Science, 2025, 78.4%",
					"Skills: Java, Spring Boot, SQL, PostgreSQL, Git, REST API, HTML, CSS",
					"Project: library booking app (Spring Boot, React, PostgreSQL)",
					"Internship: 2 months, manual testing and API testing",
					"Languages: English, Hindi, Kannada")), true);
		}
	}

	/** A one-page PDF with plain text lines, enough for the CV parser to find skills. */
	static byte[] pdf(List<String> lines) {
		var text = new StringBuilder("BT /F1 12 Tf 50 780 Td 18 TL ");
		for (String l : lines) {
			text.append('(').append(l.replace("\\", "").replace("(", "").replace(")", "")).append(") Tj T* ");
		}
		text.append("ET");
		List<String> objs = List.of("<< /Type /Catalog /Pages 2 0 R >>",
				"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
				"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
				"<< /Length " + text.length() + " >>\nstream\n" + text + "\nendstream",
				"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>");
		var out = new ByteArrayOutputStream();
		List<Integer> offsets = new ArrayList<>();
		write(out, "%PDF-1.4\n");
		for (int i = 0; i < objs.size(); i++) {
			offsets.add(out.size());
			write(out, (i + 1) + " 0 obj\n" + objs.get(i) + "\nendobj\n");
		}
		int xref = out.size();
		write(out, "xref\n0 " + (objs.size() + 1) + "\n0000000000 65535 f \n");
		for (int o : offsets) {
			write(out, "%010d 00000 n \n".formatted(o));
		}
		write(out, "trailer\n<< /Size " + (objs.size() + 1) + " /Root 1 0 R >>\nstartxref\n" + xref + "\n%%EOF\n");
		return out.toByteArray();
	}

	private static void write(ByteArrayOutputStream out, String s) {
		out.writeBytes(s.getBytes(StandardCharsets.ISO_8859_1));
	}

	/** Dates are relative to today (India time), so the demo drives never go stale. */
	private static String day(int days, int hour) {
		return "((date_trunc('day', now() AT TIME ZONE 'Asia/Kolkata') + interval '%d days %d hours') AT TIME ZONE 'Asia/Kolkata')"
			.formatted(days, hour);
	}

	private static final String SQL = """
			INSERT INTO companies (id, name, slug, active, created_at, updated_at)
			VALUES ('%1$s', 'Wipro (demo)', 'wipro-demo', true, now(), now())
			ON CONFLICT (id) DO UPDATE SET active = true;

			INSERT INTO users (id, role, email, password_hash, status, created_at, updated_at, must_change_password)
			VALUES ('%2$s', 'ADMIN', 'admin@demo.example', 'reset-below', 'ACTIVE', now(), now(), false)
			ON CONFLICT DO NOTHING;

			INSERT INTO users (id, role, email, password_hash, status, created_at, updated_at, must_change_password)
			VALUES ('%3$s', 'RECRUITER', 'recruiter@demo.example', 'reset-below', 'ACTIVE', now(), now(), false)
			ON CONFLICT DO NOTHING;

			INSERT INTO recruiter_profiles (user_id, company_id, display_name, created_at, created_by)
			VALUES ('%3$s', '%1$s', 'Priya Sharma', now(), '%2$s')
			ON CONFLICT DO NOTHING;

			INSERT INTO drives (id, company_id, created_by, title, description, venue_name, venue_address, venue_city,
			                    starts_at, reporting_at, ends_at, enrollment_cap, approval_mode, status, active_count,
			                    created_at, updated_at, opened_at)
			VALUES ('00000000-0000-4000-8000-00000000d001', '%1$s', '%3$s',
			        'Freshers walk-in: Java and Technical Support',
			        'Walk-in interviews for 2024 to 2026 graduates. Aptitude test, technical round and HR round on the same day.',
			        'Wipro Electronic City Campus', 'Doddakannelli, Sarjapur Road', 'BENGALURU',
			        %4$s, %5$s, %10$s, 100, 'AUTO', 'OPEN', 0, now(), now(), now())
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_roles (id, drive_id, position, name, description, openings, min_experience_months, min_pct,
			                         degrees, branches, batch_years)
			VALUES ('00000000-0000-4000-8000-00000000e001', '00000000-0000-4000-8000-00000000d001', 0, 'Java Developer',
			        'Build and test backend services in Java and Spring.', 6, 0, 60, '{}', '{}', '{2024,2025,2026}'),
			       ('00000000-0000-4000-8000-00000000e002', '00000000-0000-4000-8000-00000000d001', 1, 'Technical Support',
			        'Help customers solve product issues over chat and phone.', 4, 0, 50, '{}', '{}', '{}')
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_role_skills (role_id, skill_code, kind) VALUES
			  ('00000000-0000-4000-8000-00000000e001', 'JAVA', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e001', 'SQL', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e001', 'SPRING', 'PREFERRED'),
			  ('00000000-0000-4000-8000-00000000e001', 'GIT', 'PREFERRED'),
			  ('00000000-0000-4000-8000-00000000e002', 'TECH_SUPPORT', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e002', 'ENGLISH_COMMUNICATION', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e002', 'TICKETING', 'PREFERRED')
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_faqs (id, drive_id, position, question, answer) VALUES
			  ('00000000-0000-4000-8000-00000000f001', '00000000-0000-4000-8000-00000000d001', 0,
			   'What should I bring?', 'Two printed copies of your CV, a photo ID and your mark sheets.'),
			  ('00000000-0000-4000-8000-00000000f002', '00000000-0000-4000-8000-00000000d001', 1,
			   'How long will it take?', 'Plan for the whole day. Results are shared the same evening.')
			ON CONFLICT DO NOTHING;

			INSERT INTO drives (id, company_id, created_by, title, description, venue_name, venue_address, venue_city,
			                    starts_at, reporting_at, ends_at, enrollment_cap, approval_mode, status, active_count,
			                    created_at, updated_at, opened_at)
			VALUES ('00000000-0000-4000-8000-00000000d002', '%1$s', '%3$s',
			        'Customer Support walk-in (voice and non-voice)',
			        'Any graduate can apply. Communication round, typing test and HR round.',
			        'Wipro Kodathi Campus', 'Sarjapur Road, Kodathi', 'BENGALURU',
			        %6$s, %7$s, %11$s, 40, 'MANUAL', 'OPEN', 0, now(), now(), now())
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_roles (id, drive_id, position, name, description, openings, min_experience_months, min_pct,
			                         degrees, branches, batch_years)
			VALUES ('00000000-0000-4000-8000-00000000e003', '00000000-0000-4000-8000-00000000d002', 0,
			        'Customer Support Associate', 'Answer customer calls and chats in English.', 10, 0, NULL, '{}', '{}', '{}')
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_role_skills (role_id, skill_code, kind) VALUES
			  ('00000000-0000-4000-8000-00000000e003', 'CUSTOMER_SUPPORT', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e003', 'ENGLISH_COMMUNICATION', 'PREFERRED')
			ON CONFLICT DO NOTHING;

			INSERT INTO drives (id, company_id, created_by, title, description, venue_name, venue_address, venue_city,
			                    starts_at, reporting_at, ends_at, enrollment_cap, approval_mode, status, active_count,
			                    created_at, updated_at, opened_at)
			VALUES ('00000000-0000-4000-8000-00000000d003', '%1$s', '%3$s',
			        'Data and testing walk-in',
			        'For graduates who enjoy numbers and finding bugs. Online test, case discussion and HR round.',
			        'Wipro Gachibowli Campus', 'Gachibowli, Financial District', 'HYDERABAD',
			        %8$s, %9$s, %12$s, 60, 'AUTO', 'OPEN', 0, now(), now(), now())
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_roles (id, drive_id, position, name, description, openings, min_experience_months, min_pct,
			                         degrees, branches, batch_years)
			VALUES ('00000000-0000-4000-8000-00000000e004', '00000000-0000-4000-8000-00000000d003', 0, 'Data Analyst',
			        'Clean data, build dashboards and explain what the numbers mean.', 5, 0, 65, '{}', '{}', '{}'),
			       ('00000000-0000-4000-8000-00000000e005', '00000000-0000-4000-8000-00000000d003', 1, 'QA Engineer',
			        'Write test cases, test APIs and report bugs clearly.', 5, 0, 55, '{}', '{}', '{}')
			ON CONFLICT DO NOTHING;

			INSERT INTO drive_role_skills (role_id, skill_code, kind) VALUES
			  ('00000000-0000-4000-8000-00000000e004', 'SQL', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e004', 'EXCEL', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e004', 'PYTHON', 'PREFERRED'),
			  ('00000000-0000-4000-8000-00000000e004', 'POWER_BI', 'PREFERRED'),
			  ('00000000-0000-4000-8000-00000000e005', 'MANUAL_TESTING', 'REQUIRED'),
			  ('00000000-0000-4000-8000-00000000e005', 'API_TESTING', 'PREFERRED'),
			  ('00000000-0000-4000-8000-00000000e005', 'SQL', 'PREFERRED')
			ON CONFLICT DO NOTHING;

			UPDATE drives SET starts_at = %4$s, reporting_at = %5$s, ends_at = %10$s, updated_at = now()
			WHERE id = '00000000-0000-4000-8000-00000000d001' AND starts_at < now() + interval '3 days';

			UPDATE drives SET starts_at = %6$s, reporting_at = %7$s, ends_at = %11$s, updated_at = now()
			WHERE id = '00000000-0000-4000-8000-00000000d002' AND starts_at < now() + interval '3 days';

			UPDATE drives SET starts_at = %8$s, reporting_at = %9$s, ends_at = %12$s, updated_at = now()
			WHERE id = '00000000-0000-4000-8000-00000000d003' AND starts_at < now() + interval '3 days';

			UPDATE drives SET status = 'OPEN', close_reason = NULL, closed_at = NULL, updated_at = now()
			WHERE company_id = '%1$s' AND id IN ('00000000-0000-4000-8000-00000000d001',
			      '00000000-0000-4000-8000-00000000d002', '00000000-0000-4000-8000-00000000d003')
			  AND status <> 'OPEN' AND active_count < enrollment_cap;
			""".formatted(COMPANY, ADMIN, RECRUITER, day(12, 10), day(12, 9), day(14, 10), day(14, 9), day(16, 11),
			day(16, 10), day(12, 17), day(14, 17), day(16, 17));

}
