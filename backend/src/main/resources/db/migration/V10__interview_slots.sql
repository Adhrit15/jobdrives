-- Interview slots (D-70): the drive's day, from its start to its end time, split into slots of
-- about slot_size people. Active enrollments (PENDING, CONFIRMED) hold a slot, earliest free first.

ALTER TABLE drives ADD COLUMN ends_at timestamptz;
ALTER TABLE drives ADD COLUMN slot_size int NOT NULL DEFAULT 10 CHECK (slot_size BETWEEN 1 AND 100);
-- Drives created before slots existed run for eight hours from their start.
UPDATE drives SET ends_at = starts_at + interval '8 hours';
ALTER TABLE drives ALTER COLUMN ends_at SET NOT NULL;
ALTER TABLE drives ADD CONSTRAINT drives_ends_after_start CHECK (ends_at > starts_at);

CREATE TABLE interview_slots (
    id        uuid        PRIMARY KEY,
    drive_id  uuid        NOT NULL REFERENCES drives (id) ON DELETE CASCADE,
    position  smallint    NOT NULL,
    starts_at timestamptz NOT NULL,
    ends_at   timestamptz NOT NULL,
    capacity  int         NOT NULL CHECK (capacity BETWEEN 1 AND 100),
    UNIQUE (drive_id, position),
    CHECK (ends_at > starts_at)
);

ALTER TABLE enrollments ADD COLUMN slot_id uuid REFERENCES interview_slots (id) ON DELETE SET NULL;
CREATE INDEX enrollments_slot_idx ON enrollments (slot_id);
