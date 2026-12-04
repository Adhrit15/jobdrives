package com.jobdrive.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

/**
 * Nightly CV retention, drive cut-off and reconfirmation jobs. One backend instance for now
 * (D-23); add ShedLock before running several.
 */
@Configuration
@EnableScheduling
class SchedulingConfig {
}
