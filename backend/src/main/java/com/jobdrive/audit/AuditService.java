package com.jobdrive.audit;

import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.slf4j.MDC;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.RequestIdFilter;

import tools.jackson.databind.json.JsonMapper;

/**
 * Append-only audit trail (enrollment, approval, drive state, admin actions). {@link #record}
 * must run inside the caller's transaction, so the entry and the change commit or roll back
 * together; it refuses to run without one.
 */
@Service
public class AuditService {

	private final JdbcClient jdbc;
	private final JsonMapper json;
	private final Clock clock;

	AuditService(JdbcClient jdbc, JsonMapper json, Clock clock) {
		this.jdbc = jdbc;
		this.json = json;
		this.clock = clock;
	}

	/** Who did it. {@code SYSTEM} is for scheduled jobs and bootstrap. */
	public record Actor(UUID id, String role) {
		public static final Actor SYSTEM = new Actor(null, "SYSTEM");
	}

	@Transactional(propagation = Propagation.MANDATORY)
	public void record(Actor actor, String action, String entityType, Object entityId,
			Map<String, ?> before, Map<String, ?> after) {
		jdbc.sql("""
				insert into audit_log (at, actor_id, actor_role, action, entity_type, entity_id, before, after, request_id)
				values (:at, :actorId, :actorRole, :action, :entityType, :entityId,
				        cast(:before as jsonb), cast(:after as jsonb), :requestId)
				""")
			.param("at", java.sql.Timestamp.from(clock.instant()))
			.param("actorId", actor.id())
			.param("actorRole", actor.role())
			.param("action", action)
			.param("entityType", entityType)
			.param("entityId", String.valueOf(entityId))
			.param("before", toJson(before))
			.param("after", toJson(after))
			.param("requestId", MDC.get(RequestIdFilter.MDC_KEY))
			.update();
	}

	public record Entry(long id, java.time.Instant at, UUID actorId, String actorRole, String action,
			String entityType, String entityId, Object before, Object after, String requestId) {
	}

	public record Page(List<Entry> items, Long nextBefore) {
	}

	/**
	 * Newest first, keyset-paged: pass the previous page's {@code nextBefore} to continue.
	 * Filters are optional.
	 */
	@Transactional(readOnly = true)
	public Page search(String entityType, String entityId, UUID actorId, Long before, int limit) {
		int size = Math.clamp(limit, 1, 200);
		List<Entry> rows = jdbc.sql("""
				select id, at, actor_id, actor_role, action, entity_type, entity_id,
				       before::text as before_json, after::text as after_json, request_id
				from audit_log
				where (cast(:entityType as varchar) is null or entity_type = :entityType)
				  and (cast(:entityId as varchar) is null or entity_id = :entityId)
				  and (cast(:actorId as uuid) is null or actor_id = :actorId)
				  and (cast(:before as bigint) is null or id < :before)
				order by id desc
				limit :limit
				""")
			.param("entityType", entityType)
			.param("entityId", entityId)
			.param("actorId", actorId)
			.param("before", before)
			.param("limit", size + 1)
			.query((rs, i) -> new Entry(rs.getLong("id"), rs.getTimestamp("at").toInstant(),
					rs.getObject("actor_id", UUID.class), rs.getString("actor_role"), rs.getString("action"),
					rs.getString("entity_type"), rs.getString("entity_id"), fromJson(rs.getString("before_json")),
					fromJson(rs.getString("after_json")), rs.getString("request_id")))
			.list();
		boolean more = rows.size() > size;
		List<Entry> page = more ? rows.subList(0, size) : rows;
		return new Page(page, more ? page.getLast().id() : null);
	}

	private String toJson(Map<String, ?> value) {
		return value == null ? null : json.writeValueAsString(value);
	}

	private Object fromJson(String value) {
		return value == null ? null : json.readValue(value, Object.class);
	}

}
