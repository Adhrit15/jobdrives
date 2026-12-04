-- Step 1.1: users, OTP challenges, refresh tokens (D-16, D-19, D-20)

CREATE TABLE users (
    id            uuid PRIMARY KEY,
    role          varchar(16)  NOT NULL CHECK (role IN ('SEEKER', 'RECRUITER', 'ADMIN')),
    phone         varchar(16)  UNIQUE,            -- E.164, e.g. +919876543210
    email         citext       UNIQUE,
    password_hash varchar(100),                   -- staff only (bcrypt)
    status        varchar(16)  NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'DISABLED', 'DELETED')),
    created_at    timestamptz  NOT NULL,
    updated_at    timestamptz  NOT NULL,
    last_login_at timestamptz,
    CONSTRAINT users_has_identifier CHECK (phone IS NOT NULL OR email IS NOT NULL),
    CONSTRAINT users_staff_need_password CHECK (role = 'SEEKER' OR password_hash IS NOT NULL),
    CONSTRAINT users_staff_need_email CHECK (role = 'SEEKER' OR email IS NOT NULL)
);

CREATE TABLE otp_challenges (
    id          uuid PRIMARY KEY,
    channel     varchar(8)   NOT NULL CHECK (channel IN ('SMS', 'EMAIL')),
    destination varchar(254) NOT NULL,            -- normalised phone or lower-cased email
    code_hash   varchar(64)  NOT NULL,            -- hex HMAC-SHA256(pepper, id:code)
    attempts    int          NOT NULL DEFAULT 0,
    expires_at  timestamptz  NOT NULL,
    consumed_at timestamptz,
    created_at  timestamptz  NOT NULL
);
CREATE INDEX otp_challenges_destination_idx ON otp_challenges (destination, created_at DESC);

CREATE TABLE refresh_tokens (
    id          uuid PRIMARY KEY,
    user_id     uuid         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    family_id   uuid         NOT NULL,            -- all rotations of one login share a family
    token_hash  varchar(64)  NOT NULL UNIQUE,     -- hex SHA-256 of the opaque token
    expires_at  timestamptz  NOT NULL,
    created_at  timestamptz  NOT NULL,
    revoked_at  timestamptz
);
CREATE INDEX refresh_tokens_family_idx ON refresh_tokens (family_id);
CREATE INDEX refresh_tokens_user_idx ON refresh_tokens (user_id);
