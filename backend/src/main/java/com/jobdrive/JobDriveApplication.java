package com.jobdrive;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@SpringBootApplication
@ConfigurationPropertiesScan
public class JobDriveApplication {

	public static void main(String[] args) {
		com.jobdrive.config.DatabaseUrl.apply();
		SpringApplication.run(JobDriveApplication.class, args);
	}

}
