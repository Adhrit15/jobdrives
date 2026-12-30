-- Job openings (D-84): posted like a drive but with no day, venue, seats or slots. They share the
-- drives tables, so matching, chat, the CV bank and CV copies work for both. For a job, starts_at,
-- reporting_at and ends_at all hold the moment applications close.

ALTER TABLE drives ADD COLUMN kind varchar(5) NOT NULL DEFAULT 'DRIVE' CHECK (kind IN ('DRIVE', 'JOB'));
ALTER TABLE drives ADD COLUMN employment_type varchar(12)
    CHECK (employment_type IN ('FULL_TIME', 'PART_TIME', 'INTERNSHIP', 'CONTRACT'));
ALTER TABLE drives ADD COLUMN work_mode varchar(8) CHECK (work_mode IN ('ONSITE', 'HYBRID', 'REMOTE'));
ALTER TABLE drives ADD COLUMN salary varchar(100) NOT NULL DEFAULT '';

ALTER TABLE drives DROP CONSTRAINT drives_ends_after_start;
ALTER TABLE drives ADD CONSTRAINT drives_ends_after_start CHECK (kind = 'JOB' OR ends_at > starts_at);

-- Only a remote job has no city.
ALTER TABLE drives ALTER COLUMN venue_city DROP NOT NULL;
ALTER TABLE drives ADD CONSTRAINT drives_city CHECK (venue_city IS NOT NULL OR (kind = 'JOB' AND work_mode = 'REMOTE'));
ALTER TABLE drives ADD CONSTRAINT drives_job_terms
    CHECK (kind = 'DRIVE' OR (employment_type IS NOT NULL AND work_mode IS NOT NULL));
