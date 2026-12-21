package com.jobdrive.company;

import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

interface CompanyRepository extends JpaRepository<Company, UUID> {

	boolean existsBySlug(String slug);

	boolean existsBySlugAndIdNot(String slug, UUID id);

	/** Each company with how many recruiters it has, by name. */
	@Query("""
			select c, count(r) from Company c left join RecruiterProfile r on r.companyId = c.id and r.status = 'ACTIVE'
			group by c order by case when c.approval = 'PENDING' then 0 else 1 end, lower(c.name)
			""")
	List<Object[]> findAllWithRecruiterCounts();

}
