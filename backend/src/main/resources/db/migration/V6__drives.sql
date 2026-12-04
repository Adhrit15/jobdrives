-- Step 1.5: drives, their roles, eligibility rules, skills and FAQs (D-04, D-06 to D-08, D-53 to D-58)

CREATE TABLE drives (
    id              uuid         PRIMARY KEY,
    company_id      uuid         NOT NULL REFERENCES companies (id),
    created_by      uuid         NOT NULL REFERENCES users (id),
    title           varchar(120) NOT NULL,
    description     text         NOT NULL CHECK (char_length(description) <= 4000),
    venue_name      varchar(160) NOT NULL,
    venue_address   varchar(400) NOT NULL,
    venue_city      varchar(40)  NOT NULL REFERENCES cities (code),
    time_zone       varchar(40)  NOT NULL DEFAULT 'Asia/Kolkata',
    starts_at       timestamptz  NOT NULL,
    reporting_at    timestamptz  NOT NULL,
    enrollment_cap  int          NOT NULL CHECK (enrollment_cap BETWEEN 1 AND 5000),
    approval_mode   varchar(8)   NOT NULL DEFAULT 'AUTO' CHECK (approval_mode IN ('AUTO', 'MANUAL')),
    status          varchar(8)   NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT', 'OPEN', 'CLOSED')),
    close_reason    varchar(12)  CHECK (close_reason IN ('CAP_REACHED', 'CUTOFF', 'MANUAL')),
    -- PENDING + CONFIRMED enrollments; kept in step with the enrollments table under the drive row lock.
    active_count    int          NOT NULL DEFAULT 0 CHECK (active_count >= 0),
    created_at      timestamptz  NOT NULL,
    updated_at      timestamptz  NOT NULL,
    opened_at       timestamptz,
    closed_at       timestamptz,
    CHECK (reporting_at <= starts_at),
    CHECK (active_count <= enrollment_cap)
);
CREATE INDEX drives_company_idx ON drives (company_id, starts_at DESC);
CREATE INDEX drives_open_idx ON drives (starts_at) WHERE status = 'OPEN';

-- Empty eligibility arrays mean "any".
CREATE TABLE drive_roles (
    id                    uuid         PRIMARY KEY,
    drive_id              uuid         NOT NULL REFERENCES drives (id) ON DELETE CASCADE,
    position              smallint     NOT NULL,
    name                  varchar(120) NOT NULL,
    description           text         NOT NULL DEFAULT '' CHECK (char_length(description) <= 2000),
    openings              int          NOT NULL CHECK (openings BETWEEN 1 AND 1000),
    min_experience_months int          NOT NULL DEFAULT 0 CHECK (min_experience_months BETWEEN 0 AND 600),
    min_pct               numeric(5,2) CHECK (min_pct BETWEEN 0 AND 100),
    degrees               varchar(20)[] NOT NULL DEFAULT '{}',
    branches              varchar(20)[] NOT NULL DEFAULT '{}',
    batch_years           smallint[]    NOT NULL DEFAULT '{}',
    UNIQUE (drive_id, position)
);

CREATE TABLE drive_role_skills (
    role_id    uuid        NOT NULL REFERENCES drive_roles (id) ON DELETE CASCADE,
    skill_code varchar(40) NOT NULL REFERENCES skills (code),
    kind       varchar(10) NOT NULL CHECK (kind IN ('REQUIRED', 'PREFERRED')),
    PRIMARY KEY (role_id, skill_code)
);

CREATE TABLE drive_faqs (
    id       uuid          PRIMARY KEY,
    drive_id uuid          NOT NULL REFERENCES drives (id) ON DELETE CASCADE,
    position smallint      NOT NULL,
    question varchar(300)  NOT NULL,
    answer   varchar(2000) NOT NULL,
    UNIQUE (drive_id, position)
);
