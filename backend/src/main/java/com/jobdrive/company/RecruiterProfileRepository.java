package com.jobdrive.company;

import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

interface RecruiterProfileRepository extends JpaRepository<RecruiterProfile, UUID> {

	String VIEW = """
			select new com.jobdrive.company.RecruiterView(u.id, u.email, r.displayName, c.id, c.name, c.active,
			       u.status, u.mustChangePassword, u.lastLoginAt, r.createdAt, r.status, r.companyAdmin)
			from RecruiterProfile r join User u on u.id = r.userId join Company c on c.id = r.companyId
			""";

	@Query(VIEW + " order by lower(c.name), lower(r.displayName)")
	List<RecruiterView> findAllViews();

	@Query(VIEW + " where c.id = :companyId order by lower(r.displayName)")
	List<RecruiterView> findViewsByCompany(UUID companyId);

	@Query(VIEW + " where u.id = :userId")
	RecruiterView findView(UUID userId);

}
