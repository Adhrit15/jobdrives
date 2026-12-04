-- Step 1.2: companies, recruiter accounts, audit log

CREATE TABLE companies (
    id          uuid PRIMARY KEY,
    name        varchar(120) NOT NULL,
    slug        varchar(80)  NOT NULL UNIQUE,     -- lower-case, derived from name
    active      boolean      NOT NULL DEFAULT true,
    created_at  timestamptz  NOT NULL,
    updated_at  timestamptz  NOT NULL
);
CREATE UNIQUE INDEX companies_name_ci_idx ON companies (lower(name));

CREATE TABLE recruiter_profiles (
    user_id      uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    company_id   uuid         NOT NULL REFERENCES companies (id),
    display_name varchar(80)  NOT NULL,
    created_at   timestamptz  NOT NULL,
    created_by   uuid         NOT NULL REFERENCES users (id)
);
CREATE INDEX recruiter_profiles_company_idx ON recruiter_profiles (company_id);

-- Staff created by an admin get a temporary password and must replace it at first sign-in.
ALTER TABLE users ADD COLUMN must_change_password boolean NOT NULL DEFAULT false;

-- Append-only. Written in the same transaction as the change it describes.
CREATE TABLE audit_log (
    id          bigserial    PRIMARY KEY,
    at          timestamptz  NOT NULL,
    actor_id    uuid,                             -- null for system actions
    actor_role  varchar(16),
    action      varchar(64)  NOT NULL,            -- e.g. RECRUITER_CREATED
    entity_type varchar(32)  NOT NULL,            -- e.g. USER, COMPANY, DRIVE, ENROLLMENT
    entity_id   varchar(64)  NOT NULL,
    before      jsonb,
    after       jsonb,
    request_id  varchar(64)
);
CREATE INDEX audit_log_entity_idx ON audit_log (entity_type, entity_id, id DESC);
CREATE INDEX audit_log_actor_idx ON audit_log (actor_id, id DESC);

-- Enforce append-only at the database level too.
CREATE FUNCTION audit_log_immutable() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'audit_log is append-only';
END;
$$;
CREATE TRIGGER audit_log_no_update BEFORE UPDATE OR DELETE ON audit_log
    FOR EACH ROW EXECUTE FUNCTION audit_log_immutable();
