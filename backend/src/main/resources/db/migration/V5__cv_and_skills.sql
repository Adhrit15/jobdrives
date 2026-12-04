-- Step 1.4: CVs, the skill taxonomy and seeker skill tags (D-15, D-21, D-47 to D-50)

-- Loaded from taxonomy/skills.vN.yaml at startup; the table exists so tags and role skills
-- can reference codes with foreign keys.
CREATE TABLE skills (
    code             varchar(40) PRIMARY KEY,
    name             varchar(80) NOT NULL,
    category         varchar(40) NOT NULL,
    taxonomy_version varchar(8)  NOT NULL,
    active           boolean     NOT NULL DEFAULT true
);

-- One current CV per seeker (D-47). Uploading again replaces the file and the row.
CREATE TABLE cv_documents (
    id               uuid         PRIMARY KEY,
    seeker_id        uuid         NOT NULL UNIQUE REFERENCES users (id) ON DELETE CASCADE,
    storage_key      varchar(200) NOT NULL,
    file_name        varchar(200) NOT NULL,
    mime             varchar(100) NOT NULL,
    size_bytes       int          NOT NULL CHECK (size_bytes > 0 AND size_bytes <= 5242880),
    sha256           varchar(64)  NOT NULL,
    extracted_text   text,
    taxonomy_version varchar(8)   NOT NULL,
    consent_at       timestamptz  NOT NULL,
    consent_version  varchar(40)  NOT NULL,
    uploaded_at      timestamptz  NOT NULL,
    retention_until  timestamptz  NOT NULL
);
CREATE INDEX cv_documents_retention_idx ON cv_documents (retention_until);

-- AUTO tags come from the CV; MANUAL ones the seeker added. A tag the seeker removes is
-- kept as hidden, so uploading the CV again doesn't bring it back.
CREATE TABLE seeker_skills (
    seeker_id  uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    skill_code varchar(40) NOT NULL REFERENCES skills (code),
    source     varchar(8)  NOT NULL CHECK (source IN ('AUTO', 'MANUAL')),
    hidden     boolean     NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL,
    PRIMARY KEY (seeker_id, skill_code)
);
