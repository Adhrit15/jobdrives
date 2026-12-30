package com.jobdrive.enrollment;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore;
import com.jobdrive.notify.NotificationService;

/** Recruiter announcements to a drive's enrollees, and the per-enrollment query thread (Phase 2). */
@Service
public class MessagingService {

	public record Announcement(UUID id, String body, Instant createdAt) {
	}

	public record Message(UUID id, String senderRole, String body, Instant createdAt, boolean mine) {
	}

	public record Thread(UUID enrollmentId, String driveTitle, String roleName, String seekerName, String status,
			List<Message> messages, boolean job) {
	}

	private final JdbcClient jdbc;
	private final EnrollmentService enrollments;
	private final DriveService drives;
	private final DriveStore store;
	private final NotificationService notifications;
	private final AuditService audit;
	private final Clock clock;

	MessagingService(JdbcClient jdbc, EnrollmentService enrollments, DriveService drives, DriveStore store,
			NotificationService notifications, AuditService audit, Clock clock) {
		this.jdbc = jdbc;
		this.enrollments = enrollments;
		this.drives = drives;
		this.store = store;
		this.notifications = notifications;
		this.audit = audit;
		this.clock = clock;
	}

	// ----- announcements

	@Transactional
	public Announcement announce(UUID recruiterId, UUID driveId, String body) {
		DriveStore.DriveRow d = drives.owned(recruiterId, driveId, false);
		if ("DRAFT".equals(d.status())) {
			throw new ApiException(HttpStatus.CONFLICT, "DRIVE_NOT_PUBLISHED", "Publish the drive before announcing.");
		}
		UUID id = UUID.randomUUID();
		Instant now = clock.instant();
		String text = body.strip();
		jdbc.sql("insert into announcements (id, drive_id, author_id, body, created_at) values (:id, :d, :a, :b, :now)")
			.param("id", id)
			.param("d", driveId)
			.param("a", recruiterId)
			.param("b", text)
			.param("now", Timestamp.from(now))
			.update();
		List<UUID> recipients = jdbc.sql("""
				select seeker_id from enrollments where drive_id = :d and seeker_id is not null
				  and status in ('PENDING', 'CONFIRMED', 'WAITLISTED')
				""")
			.param("d", driveId)
			.query(UUID.class)
			.list();
		for (UUID seeker : recipients) {
			notifications.notify(seeker, "ANNOUNCEMENT", d.title(), text, driveId, null);
		}
		audit.record(new Actor(recruiterId, "RECRUITER"), "ANNOUNCEMENT_SENT", "DRIVE", driveId, null,
				Map.of("announcementId", id, "recipients", recipients.size()));
		return new Announcement(id, text, now);
	}

	@Transactional(readOnly = true)
	public List<Announcement> forRecruiter(UUID recruiterId, UUID driveId) {
		drives.owned(recruiterId, driveId, false);
		return list(driveId);
	}

	/** Seekers see a drive's announcements once they have enrolled in it (any status). */
	@Transactional(readOnly = true)
	public List<Announcement> forSeeker(UUID seekerId, UUID driveId) {
		Boolean enrolled = jdbc.sql("select exists(select 1 from enrollments where drive_id = :d and seeker_id = :s)")
			.param("d", driveId)
			.param("s", seekerId)
			.query(Boolean.class)
			.single();
		if (!enrolled) {
			return List.of();
		}
		return list(driveId);
	}

	private List<Announcement> list(UUID driveId) {
		return jdbc.sql("select id, body, created_at from announcements where drive_id = :d order by created_at desc")
			.param("d", driveId)
			.query((rs, n) -> new Announcement(rs.getObject(1, UUID.class), rs.getString(2),
					rs.getTimestamp(3).toInstant()))
			.list();
	}

	// ----- threads

	@Transactional(readOnly = true)
	public Thread seekerThread(UUID seekerId, UUID enrollmentId) {
		enrollments.mine(seekerId, enrollmentId);
		return thread(enrollmentId, "SEEKER");
	}

	@Transactional(readOnly = true)
	public Thread recruiterThread(UUID recruiterId, UUID enrollmentId) {
		enrollments.forRecruiter(recruiterId, enrollmentId);
		return thread(enrollmentId, "RECRUITER");
	}

	@Transactional
	public Thread postAsSeeker(UUID seekerId, UUID enrollmentId, String body) {
		EnrollmentService.Row e = enrollments.mine(seekerId, enrollmentId);
		insert(enrollmentId, seekerId, "SEEKER", body);
		// Every recruiter of the company is notified: they share the drive (D-54).
		DriveStore.DriveRow d = store.find(e.driveId()).orElseThrow();
		UUID company = d.companyId();
		String title = d.isJob() ? "Message from an applicant" : "Question from a candidate";
		for (UUID r : jdbc.sql("select user_id from recruiter_profiles where company_id = :c and status = 'ACTIVE'").param("c", company)
			.query(UUID.class)
			.list()) {
			notifications.notify(r, "THREAD_MESSAGE", title, preview(body), e.driveId(), enrollmentId);
		}
		return thread(enrollmentId, "SEEKER");
	}

	@Transactional
	public Thread postAsRecruiter(UUID recruiterId, UUID enrollmentId, String body) {
		EnrollmentService.Row e = enrollments.forRecruiter(recruiterId, enrollmentId);
		insert(enrollmentId, recruiterId, "RECRUITER", body);
		notifications.notify(e.seekerId(), "THREAD_MESSAGE", "Reply from the recruiter", preview(body), e.driveId(),
				enrollmentId);
		return thread(enrollmentId, "RECRUITER");
	}

	private void insert(UUID enrollmentId, UUID sender, String role, String body) {
		jdbc.sql("""
				insert into enrollment_messages (id, enrollment_id, sender_id, sender_role, body, created_at)
				values (:id, :e, :s, :r, :b, :now)
				""")
			.param("id", UUID.randomUUID())
			.param("e", enrollmentId)
			.param("s", sender)
			.param("r", role)
			.param("b", body.strip())
			.param("now", Timestamp.from(clock.instant()))
			.update();
	}

	private Thread thread(UUID enrollmentId, String viewer) {
		List<Message> messages = jdbc.sql("""
				select id, sender_role, body, created_at from enrollment_messages where enrollment_id = :e order by created_at
				""")
			.param("e", enrollmentId)
			.query((rs, n) -> new Message(rs.getObject(1, UUID.class), rs.getString(2), rs.getString(3),
					rs.getTimestamp(4).toInstant(), viewer.equals(rs.getString(2))))
			.list();
		return jdbc.sql("""
				select d.title, r.name, p.full_name, e.status, d.kind = 'JOB' from enrollments e
				join drives d on d.id = e.drive_id join drive_roles r on r.id = e.role_id
				left join seeker_profiles p on p.user_id = e.seeker_id where e.id = :e
				""")
			.param("e", enrollmentId)
			.query((rs, n) -> new Thread(enrollmentId, rs.getString(1), rs.getString(2), rs.getString(3), rs.getString(4),
					messages, rs.getBoolean(5)))
			.single();
	}

	private static String preview(String body) {
		String s = body.strip();
		return s.length() <= 140 ? s : s.substring(0, 139) + "…";
	}

}
