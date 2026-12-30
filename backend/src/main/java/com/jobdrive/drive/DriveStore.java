package com.jobdrive.drive;

import java.math.BigDecimal;
import java.sql.Array;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import com.jobdrive.seeker.ReferenceData;
import com.jobdrive.seeker.ReferenceData.Kind;
import com.jobdrive.taxonomy.Taxonomy;

/** SQL for drives and their parts. Callers own the transaction. */
@Repository
public class DriveStore {

	private final JdbcClient jdbc;
	private final ReferenceData refs;
	private final Taxonomy taxonomy;

	DriveStore(JdbcClient jdbc, ReferenceData refs, Taxonomy taxonomy) {
		this.jdbc = jdbc;
		this.refs = refs;
		this.taxonomy = taxonomy;
	}

	/** The parts of a drive row that rules and locking need. */
	public record DriveRow(UUID id, UUID companyId, String status, String closeReason, String approvalMode,
			int enrollmentCap, int activeCount, Instant startsAt, Instant reportingAt, String title, Instant endsAt,
			int slotSize, String kind) {

		/** A job opening: no slots, waitlist, reconfirmation or drive day (D-84). */
		public boolean isJob() {
			return "JOB".equals(kind);
		}

		public boolean isOpen() {
			return "OPEN".equals(status);
		}

		public int slotsLeft() {
			return Math.max(0, enrollmentCap - activeCount);
		}
	}

	private static final String ROW_COLUMNS = """
			id, company_id, status, close_reason, approval_mode, enrollment_cap, active_count, starts_at, reporting_at, title,
			ends_at, slot_size, kind
			""";

	private static DriveRow row(ResultSet rs, int n) throws SQLException {
		return new DriveRow(rs.getObject("id", UUID.class), rs.getObject("company_id", UUID.class),
				rs.getString("status"), rs.getString("close_reason"), rs.getString("approval_mode"),
				rs.getInt("enrollment_cap"), rs.getInt("active_count"), rs.getTimestamp("starts_at").toInstant(),
				rs.getTimestamp("reporting_at").toInstant(), rs.getString("title"), rs.getTimestamp("ends_at").toInstant(),
				rs.getInt("slot_size"), rs.getString("kind"));
	}

	public Optional<DriveRow> find(UUID id) {
		return jdbc.sql("select " + ROW_COLUMNS + " from drives where id = :id").param("id", id).query(DriveStore::row)
			.optional();
	}

	/** Locks the drive row until the transaction ends; every change to its counts goes through this. */
	public Optional<DriveRow> lock(UUID id) {
		return jdbc.sql("select " + ROW_COLUMNS + " from drives where id = :id for update")
			.param("id", id)
			.query(DriveStore::row)
			.optional();
	}

	public void insert(UUID id, UUID companyId, UUID createdBy, DriveInput in, Instant startsAt, Instant reportingAt,
			Instant endsAt, String zone, Instant now) {
		jdbc.sql("""
				insert into drives (id, company_id, created_by, title, description, venue_name, venue_address, venue_city,
				                    time_zone, starts_at, reporting_at, ends_at, slot_size, enrollment_cap, approval_mode, status,
				                    created_at, updated_at, what_to_bring, selection_process, contact_note, map_url)
				values (:id, :company, :by, :title, :description, :venueName, :venueAddress, :venueCity,
				        :zone, :startsAt, :reportingAt, :endsAt, :slotSize, :cap, :mode, 'DRAFT', :now, :now,
				        :bring, :process, :contact, :map)
				""")
			.param("bring", in.whatToBring())
			.param("process", in.selectionProcess())
			.param("contact", in.contactNote())
			.param("map", in.mapUrl())
			.param("id", id)
			.param("company", companyId)
			.param("by", createdBy)
			.param("title", in.title())
			.param("description", in.description())
			.param("venueName", in.venueName())
			.param("venueAddress", in.venueAddress())
			.param("venueCity", in.venueCity())
			.param("zone", zone)
			.param("startsAt", Timestamp.from(startsAt))
			.param("reportingAt", Timestamp.from(reportingAt))
			.param("endsAt", Timestamp.from(endsAt))
			.param("slotSize", in.slotSize())
			.param("cap", in.enrollmentCap())
			.param("mode", in.approvalMode().name())
			.param("now", Timestamp.from(now))
			.update();
	}

	public void updateDetails(UUID id, DriveInput in, Instant startsAt, Instant reportingAt, Instant endsAt,
			Instant now) {
		jdbc.sql("""
				update drives set title = :title, description = :description, venue_name = :venueName,
				       venue_address = :venueAddress, venue_city = :venueCity, starts_at = :startsAt,
				       reporting_at = :reportingAt, ends_at = :endsAt, slot_size = :slotSize, enrollment_cap = :cap,
				       approval_mode = :mode, updated_at = :now, what_to_bring = :bring,
				       selection_process = :process, contact_note = :contact, map_url = :map
				where id = :id
				""")
			.param("bring", in.whatToBring())
			.param("process", in.selectionProcess())
			.param("contact", in.contactNote())
			.param("map", in.mapUrl())
			.param("id", id)
			.param("title", in.title())
			.param("description", in.description())
			.param("venueName", in.venueName())
			.param("venueAddress", in.venueAddress())
			.param("venueCity", in.venueCity())
			.param("startsAt", Timestamp.from(startsAt))
			.param("reportingAt", Timestamp.from(reportingAt))
			.param("endsAt", Timestamp.from(endsAt))
			.param("slotSize", in.slotSize())
			.param("cap", in.enrollmentCap())
			.param("mode", in.approvalMode().name())
			.param("now", Timestamp.from(now))
			.update();
	}

	/** All three times of a job hold the moment applications close. */
	public void insertJob(UUID id, UUID companyId, UUID createdBy, JobInput in, Instant closesAt, int cap, String zone,
			Instant now) {
		jdbc.sql("""
				insert into drives (id, company_id, created_by, kind, title, description, venue_name, venue_address, venue_city,
				                    time_zone, starts_at, reporting_at, ends_at, enrollment_cap, approval_mode, status,
				                    employment_type, work_mode, salary, created_at, updated_at)
				values (:id, :company, :by, 'JOB', :title, :description, '', '', :city, :zone, :closes, :closes, :closes, :cap,
				        'MANUAL', 'DRAFT', :type, :mode, :salary, :now, :now)
				""")
			.param("id", id)
			.param("company", companyId)
			.param("by", createdBy)
			.param("title", in.title())
			.param("description", in.description())
			.param("city", in.city())
			.param("zone", zone)
			.param("closes", Timestamp.from(closesAt))
			.param("cap", cap)
			.param("type", in.employmentType().name())
			.param("mode", in.workMode().name())
			.param("salary", in.salary())
			.param("now", Timestamp.from(now))
			.update();
	}

	public void updateJob(UUID id, JobInput in, Instant closesAt, Instant now) {
		jdbc.sql("""
				update drives set title = :title, description = :description, venue_city = :city, starts_at = :closes,
				       reporting_at = :closes, ends_at = :closes, employment_type = :type, work_mode = :mode,
				       salary = :salary, updated_at = :now
				where id = :id and kind = 'JOB'
				""")
			.param("id", id)
			.param("title", in.title())
			.param("description", in.description())
			.param("city", in.city())
			.param("closes", Timestamp.from(closesAt))
			.param("type", in.employmentType().name())
			.param("mode", in.workMode().name())
			.param("salary", in.salary())
			.param("now", Timestamp.from(now))
			.update();
	}

	public void renameRole(UUID roleId, String name, int openings) {
		jdbc.sql("update drive_roles set name = :n, openings = :o where id = :id")
			.param("n", name)
			.param("o", openings)
			.param("id", roleId)
			.update();
	}

	public void replaceRoles(UUID driveId, List<DriveInput.RoleInput> roles) {
		jdbc.sql("delete from drive_roles where drive_id = :id").param("id", driveId).update();
		short pos = 0;
		for (DriveInput.RoleInput r : roles) {
			UUID roleId = UUID.randomUUID();
			jdbc.sql("""
					insert into drive_roles (id, drive_id, position, name, description, openings, min_experience_months,
					                         min_pct, degrees, branches, batch_years)
					values (:id, :drive, :pos, :name, :description, :openings, :minExp, :minPct,
					        cast(:degrees as varchar[]), cast(:branches as varchar[]), cast(:years as smallint[]))
					""")
				.param("id", roleId)
				.param("drive", driveId)
				.param("pos", pos++)
				.param("name", r.name())
				.param("description", r.description() == null ? "" : r.description())
				.param("openings", r.openings())
				.param("minExp", r.minExperienceMonths() == null ? 0 : r.minExperienceMonths())
				.param("minPct", r.minPct())
				.param("degrees", list(r.degrees()).toArray(String[]::new))
				.param("branches", list(r.branches()).toArray(String[]::new))
				.param("years", list(r.batchYears()).stream().map(Integer::shortValue).toArray(Short[]::new))
				.update();
			for (String code : list(r.requiredSkills())) {
				insertSkill(roleId, code, "REQUIRED");
			}
			for (String code : list(r.preferredSkills())) {
				insertSkill(roleId, code, "PREFERRED");
			}
		}
	}

	private void insertSkill(UUID roleId, String code, String kind) {
		jdbc.sql("insert into drive_role_skills (role_id, skill_code, kind) values (:r, :c, :k) on conflict do nothing")
			.param("r", roleId)
			.param("c", code)
			.param("k", kind)
			.update();
	}

	public void replaceFaqs(UUID driveId, List<DriveInput.FaqInput> faqs) {
		jdbc.sql("delete from drive_faqs where drive_id = :id").param("id", driveId).update();
		short pos = 0;
		for (DriveInput.FaqInput f : list(faqs)) {
			jdbc.sql("insert into drive_faqs (id, drive_id, position, question, answer) values (:id, :d, :p, :q, :a)")
				.param("id", UUID.randomUUID())
				.param("d", driveId)
				.param("p", pos++)
				.param("q", f.question())
				.param("a", f.answer())
				.update();
		}
	}

	public void setStatus(UUID id, String status, String closeReason, Instant now) {
		jdbc.sql("""
				update drives set status = :status, close_reason = :reason, updated_at = :now,
				       opened_at = case when cast(:status as varchar) = 'OPEN' then coalesce(opened_at, cast(:now as timestamptz)) else opened_at end,
				       closed_at = case when cast(:status as varchar) = 'CLOSED' then cast(:now as timestamptz) else null end
				where id = :id
				""")
			.param("id", id)
			.param("status", status)
			.param("reason", closeReason)
			.param("now", Timestamp.from(now))
			.update();
	}

	public void addToActiveCount(UUID id, int delta) {
		jdbc.sql("update drives set active_count = active_count + :d where id = :id").param("d", delta).param("id", id)
			.update();
	}

	public void delete(UUID id) {
		jdbc.sql("delete from drives where id = :id").param("id", id).update();
	}

	/** Open drives whose reporting time has passed. */
	public List<UUID> openPastCutoff(Instant now) {
		return jdbc.sql("select id from drives where status = 'OPEN' and reporting_at <= :now")
			.param("now", Timestamp.from(now))
			.query(UUID.class)
			.list();
	}

	public List<UUID> idsForCompany(UUID companyId) {
		return jdbc.sql("select id from drives where company_id = :c order by starts_at desc, created_at desc")
			.param("c", companyId)
			.query(UUID.class)
			.list();
	}

	/** Whether the drive's company may recruit now: approved and not paused by the platform admin (D-85). */
	public boolean companyRecruiting(UUID driveId) {
		return jdbc.sql("""
				select exists(select 1 from drives d join companies c on c.id = d.company_id
				              where d.id = :id and c.active and c.approval = 'APPROVED')
				""").param("id", driveId).query(Boolean.class).single();
	}

	/** Open drives and jobs of companies that may recruit now. */
	public List<UUID> openIds() {
		return jdbc.sql("""
				select d.id from drives d join companies c on c.id = d.company_id
				where d.status = 'OPEN' and c.active and c.approval = 'APPROVED' order by d.starts_at, d.created_at
				""")
			.query(UUID.class)
			.list();
	}

	public List<UUID> allIds(int limit) {
		return jdbc.sql("select id from drives order by created_at desc limit :n").param("n", limit).query(UUID.class)
			.list();
	}

	public Optional<DriveView> view(UUID id) {
		List<DriveView> v = views(List.of(id));
		return v.isEmpty() ? Optional.empty() : Optional.of(v.getFirst());
	}

	/** Full views, in the order of {@code ids}. */
	public List<DriveView> views(Collection<UUID> ids) {
		if (ids.isEmpty()) {
			return List.of();
		}
		String[] idArray = ids.stream().map(UUID::toString).toArray(String[]::new);

		Map<UUID, List<DriveView.RoleView>> roles = new LinkedHashMap<>();
		Map<UUID, List<DriveView.Named>[]> skills = new LinkedHashMap<>();
		jdbc.sql("""
				select role_id, skill_code, kind from drive_role_skills
				where role_id in (select id from drive_roles where drive_id = any(cast(:ids as uuid[])))
				order by skill_code
				""")
			.param("ids", idArray)
			.query((rs, n) -> {
				@SuppressWarnings("unchecked")
				List<DriveView.Named>[] pair = skills.computeIfAbsent(rs.getObject("role_id", UUID.class),
						k -> new List[] { new ArrayList<>(), new ArrayList<>() });
				String code = rs.getString("skill_code");
				pair["REQUIRED".equals(rs.getString("kind")) ? 0 : 1].add(new DriveView.Named(code, taxonomy.name(code)));
				return null;
			})
			.list();

		jdbc.sql("select * from drive_roles where drive_id = any(cast(:ids as uuid[])) order by drive_id, position")
			.param("ids", idArray)
			.query((rs, n) -> {
				UUID roleId = rs.getObject("id", UUID.class);
				@SuppressWarnings("unchecked")
				List<DriveView.Named>[] sk = skills.getOrDefault(roleId, new List[] { List.of(), List.of() });
				roles.computeIfAbsent(rs.getObject("drive_id", UUID.class), k -> new ArrayList<>())
					.add(new DriveView.RoleView(roleId, rs.getString("name"), rs.getString("description"),
							rs.getInt("openings"), rs.getInt("min_experience_months"), rs.getBigDecimal("min_pct"),
							named(Kind.DEGREE, strings(rs.getArray("degrees"))),
							named(Kind.BRANCH, strings(rs.getArray("branches"))), ints(rs.getArray("batch_years")),
							List.copyOf(sk[0]), List.copyOf(sk[1])));
				return null;
			})
			.list();

		Map<UUID, List<DriveView.Faq>> faqs = new LinkedHashMap<>();
		jdbc.sql("select drive_id, question, answer from drive_faqs where drive_id = any(cast(:ids as uuid[])) order by drive_id, position")
			.param("ids", idArray)
			.query((rs, n) -> faqs.computeIfAbsent(rs.getObject("drive_id", UUID.class), k -> new ArrayList<>())
				.add(new DriveView.Faq(rs.getString("question"), rs.getString("answer"))))
			.list();

		Map<UUID, DriveView> byId = new LinkedHashMap<>();
		jdbc.sql("""
				select d.*, c.name as company_name from drives d join companies c on c.id = d.company_id
				where d.id = any(cast(:ids as uuid[]))
				""")
			.param("ids", idArray)
			.query((rs, n) -> {
				UUID id = rs.getObject("id", UUID.class);
				ZoneId zone = ZoneId.of(rs.getString("time_zone"));
				Instant starts = rs.getTimestamp("starts_at").toInstant();
				Instant reporting = rs.getTimestamp("reporting_at").toInstant();
				Instant ends = rs.getTimestamp("ends_at").toInstant();
				int cap = rs.getInt("enrollment_cap");
				int active = rs.getInt("active_count");
				String city = rs.getString("venue_city");
				byId.put(id, new DriveView(id, rs.getObject("company_id", UUID.class), rs.getString("company_name"),
						rs.getString("title"), rs.getString("description"), rs.getString("venue_name"),
						rs.getString("venue_address"), city == null ? "" : city,
						city == null ? "Remote" : refs.name(Kind.CITY, city).orElse(city), zone.getId(),
						starts.atZone(zone).toLocalDate(), starts.atZone(zone).toLocalTime(),
						reporting.atZone(zone).toLocalTime(), ends.atZone(zone).toLocalTime(), starts, reporting, ends,
						rs.getInt("slot_size"), cap, rs.getString("approval_mode"),
						rs.getString("status"), rs.getString("close_reason"), active, Math.max(0, cap - active),
						roles.getOrDefault(id, List.of()), faqs.getOrDefault(id, List.of()),
						rs.getTimestamp("created_at").toInstant(), rs.getString("what_to_bring"),
						rs.getString("selection_process"), rs.getString("contact_note"), rs.getString("map_url"),
						rs.getTimestamp("results_published_at") == null ? null
								: rs.getTimestamp("results_published_at").toInstant(),
						rs.getString("kind"), rs.getString("employment_type"), rs.getString("work_mode"),
						rs.getString("salary")));
				return null;
			})
			.list();
		return ids.stream().map(byId::get).filter(java.util.Objects::nonNull).toList();
	}

	private List<DriveView.Named> named(Kind kind, List<String> codes) {
		return codes.stream().map(c -> new DriveView.Named(c, refs.name(kind, c).orElse(c))).toList();
	}

	private static List<String> strings(Array a) throws SQLException {
		return a == null ? List.of() : Arrays.asList((String[]) a.getArray());
	}

	private static List<Integer> ints(Array a) throws SQLException {
		if (a == null) {
			return List.of();
		}
		Object[] raw = (Object[]) a.getArray();
		return Arrays.stream(raw).map(o -> ((Number) o).intValue()).sorted().toList();
	}

	static <T> List<T> list(List<T> l) {
		return l == null ? List.of() : l;
	}

	/** Not used for money: just a readable minimum percentage. */
	static BigDecimal pct(BigDecimal v) {
		return v == null ? null : v.stripTrailingZeros();
	}

}
