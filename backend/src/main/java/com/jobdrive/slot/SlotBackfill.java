package com.jobdrive.slot;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;

/** At startup, plans slots for drives saved before slots existed, so their enrollees get a time too. */
@Component
@Order(Ordered.LOWEST_PRECEDENCE - 10)
class SlotBackfill implements ApplicationRunner {

	private final SlotService slots;

	SlotBackfill(SlotService slots) {
		this.slots = slots;
	}

	@Override
	public void run(ApplicationArguments args) {
		slots.backfill();
	}

}
