package com.jobdrive.user;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface UserRepository extends JpaRepository<User, UUID> {

	Optional<User> findByPhone(String phone);

	/** The email column is citext, so this match is case-insensitive in the database. */
	Optional<User> findByEmail(String email);

	boolean existsByRole(Role role);

	Optional<User> findByGoogleSub(String googleSub);

	Optional<User> findFirstByRole(Role role);

}
