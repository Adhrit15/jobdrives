package com.jobdrive.cv;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface CvDocumentRepository extends JpaRepository<CvDocument, UUID> {

	Optional<CvDocument> findBySeekerId(UUID seekerId);

	boolean existsBySeekerId(UUID seekerId);

	List<CvDocument> findByRetentionUntilBefore(Instant cutoff);

}
