package com.jobdrive;

import org.springframework.boot.SpringApplication;

/** Runs the app against a throwaway Testcontainers Postgres: ./gradlew bootTestRun */
public class TestJobDriveApplication {

	public static void main(String[] args) {
		SpringApplication.from(JobDriveApplication::main).with(TestcontainersConfiguration.class).run(args);
	}

}
