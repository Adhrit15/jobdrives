package com.jobdrive.live;

import java.util.UUID;

import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

import com.jobdrive.drive.DriveService;
import com.jobdrive.drive.DriveStore;
import com.jobdrive.enrollment.EnrollmentQueries;
import com.jobdrive.enrollment.EnrollmentService;

/**
 * Pushes each committed change to {@code /topic/drives/{id}/enrollments}. The payload is the
 * whole changed row plus the drive's counts, so the client just replaces that row.
 */
@Component
class LiveBroadcaster {

	private static final org.slf4j.Logger log = org.slf4j.LoggerFactory.getLogger(LiveBroadcaster.class);

	/** {@code enrollee} is null for drive-only changes. */
	record Update(String type, UUID driveId, EnrollmentQueries.Enrollee enrollee, String driveStatus,
			String closeReason, int activeCount, int slotsLeft) {
	}

	private final SimpMessagingTemplate broker;
	private final EnrollmentQueries queries;
	private final DriveStore drives;

	LiveBroadcaster(SimpMessagingTemplate broker, EnrollmentQueries queries, DriveStore drives) {
		this.broker = broker;
		this.queries = queries;
		this.drives = drives;
	}

	@TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
	void onEnrollment(EnrollmentService.EnrollmentChanged e) {
		safely(() -> send("ENROLLMENT", e.driveId(), queries.enrollee(e.enrollmentId()).orElse(null)));
	}

	@TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
	void onSlots(com.jobdrive.slot.SlotService.SlotsChanged e) {
		for (java.util.UUID id : e.enrollmentIds()) {
			safely(() -> send("ENROLLMENT", e.driveId(), queries.enrollee(id).orElse(null)));
		}
	}

	@TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
	void onDrive(DriveService.DriveStateChanged e) {
		safely(() -> send("DRIVE", e.driveId(), null));
	}

	private void send(String type, UUID driveId, EnrollmentQueries.Enrollee row) {
		drives.find(driveId).ifPresent(d -> broker.convertAndSend("/topic/drives/" + driveId + "/enrollments",
				new Update(type, driveId, row, d.status(), d.closeReason(), d.activeCount(), d.slotsLeft())));
	}

	/** The change has committed; a failed broadcast must not turn the request into an error. */
	private void safely(Runnable r) {
		try {
			r.run();
		}
		catch (RuntimeException e) {
			log.warn("Live update failed: {}", e.toString());
		}
	}

}
