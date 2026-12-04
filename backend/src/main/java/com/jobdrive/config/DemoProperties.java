package com.jobdrive.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Public demo mode (D-68). When enabled, one-time codes are returned to the app so testers can
 * sign in without a real SMS or email, and demo accounts and drives are (re)created at startup.
 * Off by default, and refused under the prod profile.
 */
@ConfigurationProperties(prefix = "jobdrive.demo")
public record DemoProperties(boolean enabled) {
}
