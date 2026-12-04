package com.jobdrive.auth.otp;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;

import jakarta.persistence.LockModeType;

interface OtpChallengeRepository extends JpaRepository<OtpChallenge, UUID> {

	/** Row lock so two parallel verifies of one challenge can't both succeed or skip an attempt count. */
	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("select c from OtpChallenge c where c.id = :id")
	Optional<OtpChallenge> findForUpdate(UUID id);

}
