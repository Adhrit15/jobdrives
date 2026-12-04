-- Step 1.7 and Phase 2: enrollments with the full status lifecycle (D-03 to D-05, D-59 to D-64)

CREATE TABLE enrollments (
    id                     uuid         PRIMARY KEY,
    drive_id               uuid         NOT NULL REFERENCES drives (id) ON DELETE CASCADE,
    role_id                uuid         NOT NULL REFERENCES drive_roles (id),
    -- Null once the seeker deletes their account: drive statistics and the audit trail stay (D-22).
    seeker_id              uuid         REFERENCES users (id),
    status                 varchar(12)  NOT NULL
                           CHECK (status IN ('PENDING', 'CONFIRMED', 'REJECTED', 'WITHDRAWN', 'WAITLISTED')),
    match_score            smallint     CHECK (match_score BETWEEN 0 AND 100),
    score_override         smallint     CHECK (score_override BETWEEN 0 AND 100),
    override_reason        varchar(300),
    shortlisted            boolean      NOT NULL DEFAULT false,
    enrolled_at            timestamptz  NOT NULL,
    decided_at             timestamptz,
    decided_by             uuid         REFERENCES users (id),
    withdrawn_at           timestamptz,
    withdraw_reason        varchar(16)  CHECK (withdraw_reason IN ('SEEKER', 'NO_RECONFIRM', 'ACCOUNT_DELETED')),
    reconfirm_requested_at timestamptz,
    reconfirmed_at         timestamptz,
    updated_at             timestamptz  NOT NULL
);
-- One active enrollment per seeker per drive (D-05).
CREATE UNIQUE INDEX enrollments_one_active_idx ON enrollments (drive_id, seeker_id)
    WHERE status IN ('PENDING', 'CONFIRMED', 'WAITLISTED');
CREATE INDEX enrollments_drive_idx ON enrollments (drive_id, status, enrolled_at);
CREATE INDEX enrollments_seeker_idx ON enrollments (seeker_id);

ALTER TABLE drives ADD COLUMN reconfirm_requested_at timestamptz;
