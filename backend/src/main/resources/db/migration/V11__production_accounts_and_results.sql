-- Production (D-71 to D-78): self-service accounts, company membership with approvals,
-- drive-day tools and results, company CV copies in Google Drive.

-- Accounts: email + password or Google for every role (D-71).
ALTER TABLE users ADD COLUMN display_name varchar(80);
ALTER TABLE users ADD COLUMN email_verified_at timestamptz;
ALTER TABLE users ADD COLUMN google_sub varchar(64) UNIQUE;
-- Seekers may now have a password, and staff may sign in with Google only.
ALTER TABLE users DROP CONSTRAINT users_staff_need_password;

-- Companies register themselves; the platform admin approves them (D-72).
ALTER TABLE companies ADD COLUMN approval varchar(10) NOT NULL DEFAULT 'APPROVED'
    CHECK (approval IN ('PENDING', 'APPROVED', 'REJECTED'));
ALTER TABLE companies ADD COLUMN website varchar(200);
ALTER TABLE companies ADD COLUMN created_by uuid REFERENCES users (id);
-- Google Drive copy of CVs (D-76). The refresh token is encrypted with CONNECTOR_KEY.
ALTER TABLE companies ADD COLUMN drive_folder_id varchar(100);
ALTER TABLE companies ADD COLUMN drive_folder_url varchar(300);
ALTER TABLE companies ADD COLUMN drive_token_enc text;
ALTER TABLE companies ADD COLUMN drive_account varchar(254);
ALTER TABLE companies ADD COLUMN drive_connected_at timestamptz;

-- Recruiters ask to join a company; one of its admins approves (D-72).
ALTER TABLE recruiter_profiles ADD COLUMN company_admin boolean NOT NULL DEFAULT false;
ALTER TABLE recruiter_profiles ADD COLUMN status varchar(10) NOT NULL DEFAULT 'ACTIVE'
    CHECK (status IN ('PENDING', 'ACTIVE', 'REJECTED', 'REMOVED'));
ALTER TABLE recruiter_profiles ADD COLUMN job_title varchar(80);
ALTER TABLE recruiter_profiles ADD COLUMN decided_by uuid REFERENCES users (id);
ALTER TABLE recruiter_profiles ADD COLUMN decided_at timestamptz;
CREATE INDEX recruiter_profiles_pending_idx ON recruiter_profiles (company_id) WHERE status = 'PENDING';

-- What candidates want to know before the day (D-74).
ALTER TABLE drives ADD COLUMN what_to_bring varchar(1000) NOT NULL DEFAULT '';
ALTER TABLE drives ADD COLUMN selection_process varchar(1000) NOT NULL DEFAULT '';
ALTER TABLE drives ADD COLUMN contact_note varchar(300) NOT NULL DEFAULT '';
ALTER TABLE drives ADD COLUMN map_url varchar(500);
ALTER TABLE drives ADD COLUMN results_published_at timestamptz;

-- Drive day and results (D-73).
ALTER TABLE enrollments ADD COLUMN token_no int;
ALTER TABLE enrollments ADD COLUMN checked_in_at timestamptz;
ALTER TABLE enrollments ADD COLUMN checked_in_by uuid REFERENCES users (id);
ALTER TABLE enrollments ADD COLUMN rating smallint CHECK (rating BETWEEN 1 AND 5);
ALTER TABLE enrollments ADD COLUMN panel_note varchar(1000);
ALTER TABLE enrollments ADD COLUMN outcome varchar(12) CHECK (outcome IN ('SELECTED', 'ON_HOLD', 'NOT_SELECTED'));
ALTER TABLE enrollments ADD COLUMN outcome_note varchar(500);
ALTER TABLE enrollments ADD COLUMN outcome_at timestamptz;
ALTER TABLE enrollments ADD COLUMN outcome_by uuid REFERENCES users (id);

-- Token numbers in enrolment order for existing rows; new ones are max + 1 under the drive lock.
UPDATE enrollments e SET token_no = t.n
FROM (SELECT id, row_number() OVER (PARTITION BY drive_id ORDER BY enrolled_at, id) AS n FROM enrollments) t
WHERE e.id = t.id;
ALTER TABLE enrollments ALTER COLUMN token_no SET NOT NULL;
CREATE UNIQUE INDEX enrollments_token_idx ON enrollments (drive_id, token_no);

-- Keyword search over CV text for the company CV bank (D-75).
CREATE INDEX cv_documents_text_idx ON cv_documents
    USING gin (to_tsvector('simple', coalesce(extracted_text, '')));

-- Outbox for CV copies to a company's Google Drive, retried by a scheduled job (D-76).
CREATE TABLE cv_exports (
    id            uuid         PRIMARY KEY,
    company_id    uuid         NOT NULL REFERENCES companies (id) ON DELETE CASCADE,
    enrollment_id uuid         NOT NULL REFERENCES enrollments (id) ON DELETE CASCADE,
    status        varchar(8)   NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'DONE', 'FAILED', 'SKIPPED')),
    attempts      int          NOT NULL DEFAULT 0,
    last_error    varchar(300),
    drive_file_id varchar(100),
    created_at    timestamptz  NOT NULL,
    next_try_at   timestamptz  NOT NULL,
    done_at       timestamptz,
    UNIQUE (enrollment_id)
);
CREATE INDEX cv_exports_due_idx ON cv_exports (next_try_at) WHERE status = 'PENDING';
