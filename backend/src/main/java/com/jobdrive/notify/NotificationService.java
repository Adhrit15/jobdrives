package com.jobdrive.notify;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * In-app notifications, plus a push to the user's devices once the change has committed.
 * The row is written in the caller's transaction, so a rolled-back change notifies nobody.
 */
@Service
public class NotificationService {

	public record Notice(UUID id, String kind, String title, String body, UUID driveId, UUID enrollmentId,
			Instant createdAt, boolean read) {
	}

	public record Inbox(List<Notice> items, int unread) {
	}

	private final JdbcClient jdbc;
	private final PushSender push;
	private final Clock clock;

	NotificationService(JdbcClient jdbc, PushSender push, Clock clock) {
		this.jdbc = jdbc;
		this.push = push;
		this.clock = clock;
	}

	@Transactional(propagation = Propagation.MANDATORY)
	public void notify(UUID userId, String kind, String title, String body, UUID driveId, UUID enrollmentId) {
		if (userId == null) {
			return;
		}
		jdbc.sql("""
				insert into notifications (id, user_id, kind, title, body, drive_id, enrollment_id, created_at)
				values (:id, :user, :kind, :title, :body, :drive, :enrollment, :now)
				""")
			.param("id", UUID.randomUUID())
			.param("user", userId)
			.param("kind", kind)
			.param("title", cut(title, 120))
			.param("body", cut(body, 500))
			.param("drive", driveId)
			.param("enrollment", enrollmentId)
			.param("now", Timestamp.from(clock.instant()))
			.update();
		List<String> tokens = jdbc.sql("select token from device_tokens where user_id = :u").param("u", userId)
			.query(String.class)
			.list();
		if (tokens.isEmpty()) {
			return;
		}
		Map<String, String> data = new LinkedHashMap<>();
		data.put("kind", kind);
		if (driveId != null) {
			data.put("driveId", driveId.toString());
		}
		if (enrollmentId != null) {
			data.put("enrollmentId", enrollmentId.toString());
		}
		TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
			@Override
			public void afterCommit() {
				push.send(tokens, title, body, data);
			}
		});
	}

	@Transactional(readOnly = true)
	public Inbox inbox(UUID userId, int limit) {
		List<Notice> items = jdbc.sql("""
				select id, kind, title, body, drive_id, enrollment_id, created_at, read_at is not null as read
				from notifications where user_id = :u order by created_at desc limit :n
				""")
			.param("u", userId)
			.param("n", Math.clamp(limit, 1, 100))
			.query((rs, n) -> new Notice(rs.getObject("id", UUID.class), rs.getString("kind"), rs.getString("title"),
					rs.getString("body"), rs.getObject("drive_id", UUID.class), rs.getObject("enrollment_id", UUID.class),
					rs.getTimestamp("created_at").toInstant(), rs.getBoolean("read")))
			.list();
		Integer unread = jdbc.sql("select count(*) from notifications where user_id = :u and read_at is null")
			.param("u", userId)
			.query(Integer.class)
			.single();
		return new Inbox(items, unread);
	}

	@Transactional
	public void markAllRead(UUID userId) {
		jdbc.sql("update notifications set read_at = :now where user_id = :u and read_at is null")
			.param("u", userId)
			.param("now", Timestamp.from(clock.instant()))
			.update();
	}

	@Transactional
	public void registerDevice(UUID userId, String token, String platform) {
		jdbc.sql("""
				insert into device_tokens (token, user_id, platform, updated_at) values (:t, :u, :p, :now)
				on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform,
				                                 updated_at = excluded.updated_at
				""")
			.param("t", token)
			.param("u", userId)
			.param("p", platform)
			.param("now", Timestamp.from(clock.instant()))
			.update();
	}

	@Transactional
	public void forgetDevice(UUID userId, String token) {
		jdbc.sql("delete from device_tokens where token = :t and user_id = :u").param("t", token).param("u", userId)
			.update();
	}

	private static String cut(String s, int max) {
		return s.length() <= max ? s : s.substring(0, max - 1) + "…";
	}

}
