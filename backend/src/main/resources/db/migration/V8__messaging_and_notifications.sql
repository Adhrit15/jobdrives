-- Phase 2: announcements, per-enrollment query threads, in-app notifications and push tokens

CREATE TABLE announcements (
    id         uuid          PRIMARY KEY,
    drive_id   uuid          NOT NULL REFERENCES drives (id) ON DELETE CASCADE,
    author_id  uuid          NOT NULL REFERENCES users (id),
    body       varchar(1000) NOT NULL,
    created_at timestamptz   NOT NULL
);
CREATE INDEX announcements_drive_idx ON announcements (drive_id, created_at DESC);

CREATE TABLE enrollment_messages (
    id            uuid          PRIMARY KEY,
    enrollment_id uuid          NOT NULL REFERENCES enrollments (id) ON DELETE CASCADE,
    sender_id     uuid          REFERENCES users (id),
    sender_role   varchar(10)   NOT NULL CHECK (sender_role IN ('SEEKER', 'RECRUITER')),
    body          varchar(1000) NOT NULL,
    created_at    timestamptz   NOT NULL
);
CREATE INDEX enrollment_messages_idx ON enrollment_messages (enrollment_id, created_at);

CREATE TABLE notifications (
    id         uuid         PRIMARY KEY,
    user_id    uuid         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    kind       varchar(30)  NOT NULL,
    title      varchar(120) NOT NULL,
    body       varchar(500) NOT NULL,
    drive_id   uuid         REFERENCES drives (id) ON DELETE CASCADE,
    enrollment_id uuid      REFERENCES enrollments (id) ON DELETE CASCADE,
    created_at timestamptz  NOT NULL,
    read_at    timestamptz
);
CREATE INDEX notifications_user_idx ON notifications (user_id, created_at DESC);

CREATE TABLE device_tokens (
    token      varchar(300) PRIMARY KEY,
    user_id    uuid         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    platform   varchar(10)  NOT NULL CHECK (platform IN ('ANDROID', 'IOS', 'WEB')),
    updated_at timestamptz  NOT NULL
);
CREATE INDEX device_tokens_user_idx ON device_tokens (user_id);
