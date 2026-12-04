package com.jobdrive.seeker;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface SeekerProfileRepository extends JpaRepository<SeekerProfile, UUID> {

	@Query("select p.fullName from SeekerProfile p where p.userId = :userId")
	Optional<String> findFullName(UUID userId);

}
