package com.jobdrive.slot;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.audit.AuditService;
import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore;
import com.jobdrive.drive.DriveStore.DriveRow;
import com.jobdrive.drive.InterviewSlot;
import com.jobdrive.notify.NotificationService;

/**
 * Interview slots (D-70). A drive's day, from its start time to its end time, is split into
 * {@code ceil(cap / slotSize)} equal slots of {@code slotSize} places, so the whole cap always
 * fits. An active enrollment (PENDING or CONFIRMED) takes the earliest slot with a free place
 * when it becomes active: first come, earliest slot. Every method expects the caller to hold the
 * drive's row lock, like the rest of the enrollment lifecycle.
 */
@Service
public class SlotService {

	private static final Logger log = LoggerFactory.getLogger(SlotService.class);

	private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("h:mm a", Locale.ENGLISH);

	private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH);

	/** A slot as the recruiter sees it, with how many active enrollments it holds. */
	public record SlotView(UUID id, int number, java.time.LocalTime startTime, java.time.LocalTime endTime,
			Instant startsAt, Instant endsAt, int capacity, int filled) {
	}

	/** Published inside the transaction for enrollments whose slot changed, for the live roster. */
	public record SlotsChanged(UUID driveId, List<UUID> enrollmentIds) {
	}

	private final JdbcClient jdbc;
	private final DriveStore drives;
	private final NotificationService notifications;
	private final AuditService audit;
	private final ApplicationEventPublisher events;

	SlotService(JdbcClient jdbc, DriveStore drives, NotificationService notifications, AuditService audit,
			ApplicationEventPublisher events) {
		this.jdbc = jdbc;
		this.drives = drives;
		this.notifications = notifications;
		this.audit = audit;
		this.events = events;
	}

	// ---------------------------------------------------------------- planning

	/** [start, end] of each slot: equal whole-minute shares of the day, the last one ending at the end time. */
	static List<Instant[]> plan(Instant start, Instant end, int cap, int slotSize) {
		int n = DriveService.slotCount(cap, slotSize);
		long minutes = java.time.Duration.between(start, end).toMinutes();
		List<Instant[]> out = new ArrayList<>(n);
		for (int i = 0; i < n; i++) {
			Instant s = start.plusSeconds(60 * (minutes * i / n));
			Instant e = i == n - 1 ? end : start.plusSeconds(60 * (minutes * (i + 1) / n));
			out.add(new Instant[] { s, e });
		}
		return out;
	}

	@EventListener
	void onScheduleChanged(DriveService.DriveScheduleChanged e) {
		DriveRow d = drives.find(e.driveId()).orElseThrow();
		rebuild(d, e.recruiterId() == null ? Actor.SYSTEM : new Actor(e.recruiterId(), "RECRUITER"));
	}

	/**
	 * Plans the slots again from the drive's start, end, cap and slot size, then seats the active
	 * enrollments in their current order (earlier slot first, then who enrolled first), so the
	 * first enrolled keep the earliest slots. Anyone whose slot time changes is notified.
	 * Recruiters' manual changes to single slots are replaced.
	 */
	@Transactional(propagation = Propagation.MANDATORY)
	public void rebuild(DriveRow d, Actor actor) {
		Map<UUID, Seat> before = seats(d.id());
		List<Instant[]> plan = plan(d.startsAt(), d.endsAt(), d.enrollmentCap(), d.slotSize());
		List<UUID> existing = jdbc.sql("select id from interview_slots where drive_id = :d order by position")
			.param("d", d.id())
			.query(UUID.class)
			.list();
		List<UUID> ids = new ArrayList<>(plan.size());
		for (int i = 0; i < plan.size(); i++) {
			Instant[] t = plan.get(i);
			if (i < existing.size()) {
				jdbc.sql("update interview_slots set starts_at = :s, ends_at = :e, capacity = :c where id = :id")
					.param("s", Timestamp.from(t[0]))
					.param("e", Timestamp.from(t[1]))
					.param("c", d.slotSize())
					.param("id", existing.get(i))
					.update();
				ids.add(existing.get(i));
			}
			else {
				UUID id = UUID.randomUUID();
				jdbc.sql("""
						insert into interview_slots (id, drive_id, position, starts_at, ends_at, capacity)
						values (:id, :d, :p, :s, :e, :c)
						""")
					.param("id", id)
					.param("d", d.id())
					.param("p", i)
					.param("s", Timestamp.from(t[0]))
					.param("e", Timestamp.from(t[1]))
					.param("c", d.slotSize())
					.update();
				ids.add(id);
			}
		}
		List<UUID> order = jdbc.sql("""
				select e.id from enrollments e left join interview_slots s on s.id = e.slot_id
				where e.drive_id = :d and e.status in ('PENDING', 'CONFIRMED')
				order by s.position nulls last, e.enrolled_at, e.id
				""")
			.param("d", d.id())
			.query(UUID.class)
			.list();
		for (int k = 0; k < order.size(); k++) {
			UUID slot = ids.get(Math.min(k / d.slotSize(), ids.size() - 1));
			jdbc.sql("update enrollments set slot_id = :s where id = :id").param("s", slot).param("id", order.get(k))
				.update();
		}
		jdbc.sql("delete from interview_slots where drive_id = :d and position >= :n")
			.param("d", d.id())
			.param("n", plan.size())
			.update();
		List<UUID> changed = notifyChanges(d, before, seats(d.id()));
		audit.record(actor, "SLOTS_PLANNED", "DRIVE", d.id(), null,
				Map.of("slots", plan.size(), "slotSize", d.slotSize(), "seated", order.size(), "moved", changed.size()));
		if (!changed.isEmpty()) {
			events.publishEvent(new SlotsChanged(d.id(), changed));
		}
	}

	/** Plans slots for drives that have none (drives created before slots existed). */
	@Transactional
	public int backfill() {
		List<UUID> ids = jdbc.sql("""
				select id from drives d where kind = 'DRIVE' and not exists (select 1 from interview_slots s where s.drive_id = d.id)
				  and coalesce(close_reason, '') <> 'CUTOFF'
				""")
			.query(UUID.class)
			.list();
		for (UUID id : ids) {
			drives.lock(id).ifPresent(d -> rebuild(d, Actor.SYSTEM));
		}
		if (!ids.isEmpty()) {
			log.info("Planned interview slots for {} existing drives", ids.size());
		}
		return ids.size();
	}

	/** Plans again if the slots no longer span the drive's day or hold its cap (the demo moves its dates). */
	@Transactional(propagation = Propagation.MANDATORY)
	public void rebuildIfStale(UUID driveId) {
		DriveRow d = drives.lock(driveId).orElseThrow();
		List<SlotView> slots = slots(driveId);
		boolean stale = slots.isEmpty() || !slots.getFirst().startsAt().equals(d.startsAt())
				|| !slots.getLast().endsAt().equals(d.endsAt())
				|| slots.stream().mapToInt(SlotView::capacity).sum() < d.enrollmentCap();
		if (stale) {
			rebuild(d, Actor.SYSTEM);
		}
	}

	// ---------------------------------------------------------------- the enrollment lifecycle

	/**
	 * Gives a newly active enrollment the earliest slot with a free place. The cap never exceeds
	 * the total places, so one is always free; if a recruiter has overfilled slots by hand, the
	 * least full slot is used.
	 */
	@Transactional(propagation = Propagation.MANDATORY)
	public InterviewSlot assign(DriveRow d, UUID enrollmentId) {
		if (d.isJob()) {
			return null;
		}
		if (!jdbc.sql("select exists(select 1 from interview_slots where drive_id = :d)").param("d", d.id())
			.query(Boolean.class)
			.single()) {
			rebuild(d, Actor.SYSTEM);
			return slotOf(enrollmentId).orElse(null);
		}
		UUID slot = jdbc.sql("""
				select s.id from interview_slots s
				left join enrollments e on e.slot_id = s.id and e.status in ('PENDING', 'CONFIRMED') and e.id <> :me
				where s.drive_id = :d
				group by s.id, s.position, s.capacity
				order by count(e.id) >= s.capacity, case when count(e.id) >= s.capacity then count(e.id) else 0 end, s.position
				limit 1
				""")
			.param("d", d.id())
			.param("me", enrollmentId)
			.query(UUID.class)
			.single();
		jdbc.sql("update enrollments set slot_id = :s where id = :id").param("s", slot).param("id", enrollmentId)
			.update();
		return slotOf(enrollmentId).orElseThrow();
	}

	/** The enrollment stopped being active: its place in the slot is free again. */
	@Transactional(propagation = Propagation.MANDATORY)
	public void release(UUID enrollmentId) {
		jdbc.sql("update enrollments set slot_id = null where id = :id").param("id", enrollmentId).update();
	}

	public Optional<InterviewSlot> slotOf(UUID enrollmentId) {
		return jdbc.sql("""
				select %s from enrollments e join interview_slots s on s.id = e.slot_id where e.id = :id
				""".formatted(InterviewSlot.columns("s")))
			.param("id", enrollmentId)
			.query((rs, n) -> InterviewSlot.read(rs))
			.optional();
	}

	/** "10:00 AM to 10:42 AM on Fri 18 Dec", for messages. */
	public static String describe(InterviewSlot s) {
		ZoneId zone = ZoneId.of(DriveService.ZONE);
		return TIME.format(s.startsAt().atZone(zone)) + " to " + TIME.format(s.endsAt().atZone(zone)) + " on "
				+ DAY.format(s.startsAt().atZone(zone));
	}

	// ---------------------------------------------------------------- recruiter changes

	@Transactional(readOnly = true)
	public List<SlotView> slots(UUID driveId) {
		ZoneId zone = ZoneId.of(DriveService.ZONE);
		return jdbc.sql("""
				select s.id, s.position, s.starts_at, s.ends_at, s.capacity,
				       (select count(*) from enrollments e where e.slot_id = s.id and e.status in ('PENDING', 'CONFIRMED')) as filled
				from interview_slots s where s.drive_id = :d order by s.position
				""")
			.param("d", driveId)
			.query((rs, n) -> {
				Instant s = rs.getTimestamp("starts_at").toInstant();
				Instant e = rs.getTimestamp("ends_at").toInstant();
				return new SlotView(rs.getObject("id", UUID.class), rs.getInt("position") + 1,
						s.atZone(zone).toLocalTime(), e.atZone(zone).toLocalTime(), s, e, rs.getInt("capacity"),
						rs.getInt("filled"));
			})
			.list();
	}

	/** Moves one slot to new times on the drive's day and tells everyone in it. */
	@Transactional(propagation = Propagation.MANDATORY)
	public void retime(DriveRow d, UUID slotId, Instant startsAt, Instant endsAt, Actor actor) {
		Map<UUID, Seat> before = seats(d.id());
		int updated = jdbc.sql("update interview_slots set starts_at = :s, ends_at = :e where id = :id and drive_id = :d")
			.param("s", Timestamp.from(startsAt))
			.param("e", Timestamp.from(endsAt))
			.param("id", slotId)
			.param("d", d.id())
			.update();
		if (updated == 0) {
			throw notFound();
		}
		List<UUID> changed = notifyChanges(d, before, seats(d.id()));
		Map<String, Object> after = new LinkedHashMap<>();
		after.put("slotId", slotId);
		after.put("startsAt", startsAt.toString());
		after.put("endsAt", endsAt.toString());
		after.put("notified", changed.size());
		audit.record(actor, "SLOT_RETIMED", "DRIVE", d.id(), null, after);
		if (!changed.isEmpty()) {
			events.publishEvent(new SlotsChanged(d.id(), changed));
		}
	}

	/** Puts one active enrollment in another slot of the same drive, even a full one. */
	@Transactional(propagation = Propagation.MANDATORY)
	public void move(DriveRow d, UUID enrollmentId, UUID slotId, Actor actor) {
		Boolean ok = jdbc.sql("select exists(select 1 from interview_slots where id = :s and drive_id = :d)")
			.param("s", slotId)
			.param("d", d.id())
			.query(Boolean.class)
			.single();
		if (!ok) {
			throw notFound();
		}
		Map<UUID, Seat> before = seats(d.id());
		Seat seat = before.get(enrollmentId);
		if (seat == null) {
			throw new com.jobdrive.common.ApiException(org.springframework.http.HttpStatus.CONFLICT, "NOT_ACTIVE",
					"Only confirmed or pending candidates have an interview slot.");
		}
		jdbc.sql("update enrollments set slot_id = :s where id = :id").param("s", slotId).param("id", enrollmentId)
			.update();
		List<UUID> changed = notifyChanges(d, before, seats(d.id()));
		audit.record(actor, "SLOT_MOVED", "ENROLLMENT", enrollmentId,
				seat.slot() == null ? null : Map.of("slotId", seat.slot().id()), Map.of("slotId", slotId));
		if (!changed.isEmpty()) {
			events.publishEvent(new SlotsChanged(d.id(), changed));
		}
	}

	static com.jobdrive.common.ApiException notFound() {
		return new com.jobdrive.common.ApiException(org.springframework.http.HttpStatus.NOT_FOUND, "SLOT_NOT_FOUND",
				"That interview slot doesn't exist.");
	}

	// ---------------------------------------------------------------- internals

	/** An active enrollment and its slot (null if it has none yet). */
	private record Seat(UUID enrollmentId, UUID seekerId, InterviewSlot slot) {
	}

	private Map<UUID, Seat> seats(UUID driveId) {
		Map<UUID, Seat> out = new LinkedHashMap<>();
		jdbc.sql("""
				select e.id as enrollment_id, e.seeker_id, %s
				from enrollments e left join interview_slots s on s.id = e.slot_id
				where e.drive_id = :d and e.status in ('PENDING', 'CONFIRMED')
				""".formatted(InterviewSlot.columns("s")))
			.param("d", driveId)
			.query((rs, n) -> out.put(rs.getObject("enrollment_id", UUID.class),
					new Seat(rs.getObject("enrollment_id", UUID.class), rs.getObject("seeker_id", UUID.class),
							InterviewSlot.read(rs))))
			.list();
		return out;
	}

	/** Notifies each seeker whose interview time is new or different; returns their enrollments. */
	private List<UUID> notifyChanges(DriveRow d, Map<UUID, Seat> before, Map<UUID, Seat> after) {
		List<UUID> changed = new ArrayList<>();
		for (Seat now : after.values()) {
			Seat was = before.get(now.enrollmentId());
			InterviewSlot old = was == null ? null : was.slot();
			InterviewSlot cur = now.slot();
			if (cur == null) {
				continue;
			}
			boolean sameTime = old != null && old.startsAt().equals(cur.startsAt()) && old.endsAt().equals(cur.endsAt());
			boolean sameSlot = old != null && Objects.equals(old.id(), cur.id()) && old.number() == cur.number();
			if (sameTime && sameSlot) {
				continue;
			}
			changed.add(now.enrollmentId());
			if (old == null) {
				notifications.notify(now.seekerId(), "SLOT_ASSIGNED", "Your interview slot",
						"Your interview slot for " + d.title() + " is " + describe(cur) + ".", d.id(), now.enrollmentId());
			}
			else if (!sameTime) {
				notifications.notify(now.seekerId(), "SLOT_CHANGED", "Interview time changed",
						"Your interview slot for " + d.title() + " is now " + describe(cur) + " (was "
								+ TIME.format(old.startsAt().atZone(ZoneId.of(DriveService.ZONE))) + ").",
						d.id(), now.enrollmentId());
			}
		}
		return changed;
	}

}
