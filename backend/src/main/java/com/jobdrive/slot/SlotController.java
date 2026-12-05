package com.jobdrive.slot;

import java.time.Instant;
import java.time.LocalTime;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import com.jobdrive.audit.AuditService.Actor;
import com.jobdrive.common.ApiException;
import com.jobdrive.common.FieldErrorsException;
import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore.DriveRow;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;

/** Recruiters see a drive's interview slots, move a slot's times and move a candidate between slots (D-70). */
@RestController
class SlotController {

	private final Actions actions;

	SlotController(Actions actions) {
		this.actions = actions;
	}

	record Times(@NotNull(message = "Choose the start time") LocalTime startTime,
			@NotNull(message = "Choose the end time") LocalTime endTime) {
	}

	record SlotChoice(@NotNull(message = "Choose a slot") UUID slotId) {
	}

	@GetMapping("/api/v1/recruiter/drives/{driveId}/slots")
	List<SlotService.SlotView> slots(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId) {
		return actions.slots(id(jwt), driveId);
	}

	@PutMapping("/api/v1/recruiter/drives/{driveId}/slots/{slotId}")
	List<SlotService.SlotView> retime(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID driveId,
			@PathVariable UUID slotId, @Valid @RequestBody Times t) {
		return actions.retime(id(jwt), driveId, slotId, t);
	}

	@PutMapping("/api/v1/recruiter/enrollments/{enrollmentId}/slot")
	List<SlotService.SlotView> move(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID enrollmentId,
			@Valid @RequestBody SlotChoice c) {
		return actions.move(id(jwt), enrollmentId, c.slotId());
	}

	private static UUID id(Jwt jwt) {
		return UUID.fromString(jwt.getSubject());
	}

	/** Ownership checks and the drive lock around {@link SlotService}. */
	@Service
	static class Actions {

		private final DriveService drives;
		private final SlotService slots;
		private final JdbcClient jdbc;

		Actions(DriveService drives, SlotService slots, JdbcClient jdbc) {
			this.drives = drives;
			this.slots = slots;
			this.jdbc = jdbc;
		}

		@Transactional(readOnly = true)
		List<SlotService.SlotView> slots(UUID recruiterId, UUID driveId) {
			drives.owned(recruiterId, driveId, false);
			return slots.slots(driveId);
		}

		@Transactional
		List<SlotService.SlotView> retime(UUID recruiterId, UUID driveId, UUID slotId, Times t) {
			DriveRow d = changeable(drives.owned(recruiterId, driveId, true));
			if (!t.endTime().isAfter(t.startTime())) {
				throw new FieldErrorsException(Map.of("endTime", "The end time must be after the start time"));
			}
			ZoneId zone = ZoneId.of(DriveService.ZONE);
			var day = d.startsAt().atZone(zone).toLocalDate();
			Instant start = day.atTime(t.startTime()).atZone(zone).toInstant();
			Instant end = day.atTime(t.endTime()).atZone(zone).toInstant();
			slots.retime(d, slotId, start, end, new Actor(recruiterId, "RECRUITER"));
			return slots.slots(driveId);
		}

		@Transactional
		List<SlotService.SlotView> move(UUID recruiterId, UUID enrollmentId, UUID slotId) {
			UUID driveId = jdbc.sql("select drive_id from enrollments where id = :id")
				.param("id", enrollmentId)
				.query(UUID.class)
				.optional()
				.orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "ENROLLMENT_NOT_FOUND",
						"That enrollment doesn't exist."));
			DriveRow d = changeable(drives.owned(recruiterId, driveId, true));
			slots.move(d, enrollmentId, slotId, new Actor(recruiterId, "RECRUITER"));
			return slots.slots(driveId);
		}

		private static DriveRow changeable(DriveRow d) {
			if ("CLOSED".equals(d.status()) && "CUTOFF".equals(d.closeReason())) {
				throw new ApiException(HttpStatus.CONFLICT, "DRIVE_FINISHED", "This drive has already taken place.");
			}
			return d;
		}

	}

}
