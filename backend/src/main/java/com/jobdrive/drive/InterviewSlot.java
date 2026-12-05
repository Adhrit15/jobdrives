package com.jobdrive.drive;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalTime;
import java.time.ZoneId;
import java.util.UUID;

/**
 * An interview slot as an enrollment carries it (D-70). {@code number} counts from 1; the local
 * times are in the drive's time zone.
 */
public record InterviewSlot(UUID id, int number, LocalTime startTime, LocalTime endTime, Instant startsAt,
		Instant endsAt) {

	public static InterviewSlot of(UUID id, int position, Instant startsAt, Instant endsAt) {
		ZoneId zone = ZoneId.of(DriveService.ZONE);
		return new InterviewSlot(id, position + 1, startsAt.atZone(zone).toLocalTime(),
				endsAt.atZone(zone).toLocalTime(), startsAt, endsAt);
	}

	/**
	 * Reads the slot columns of a query that selects {@code slot_id, slot_position, slot_starts_at,
	 * slot_ends_at} (all null when the enrollment has no slot).
	 */
	public static InterviewSlot read(ResultSet rs) throws SQLException {
		UUID id = rs.getObject("slot_id", UUID.class);
		if (id == null) {
			return null;
		}
		Timestamp start = rs.getTimestamp("slot_starts_at");
		Timestamp end = rs.getTimestamp("slot_ends_at");
		return of(id, rs.getInt("slot_position"), start.toInstant(), end.toInstant());
	}

	/** Columns for {@link #read}, given the slot table's alias. */
	public static String columns(String alias) {
		return "%1$s.id as slot_id, %1$s.position as slot_position, %1$s.starts_at as slot_starts_at, %1$s.ends_at as slot_ends_at"
			.formatted(alias);
	}

}
