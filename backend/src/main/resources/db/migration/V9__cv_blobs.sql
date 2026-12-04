-- CV bytes stored in PostgreSQL. Used only when jobdrive.storage.type=DATABASE, i.e. the free
-- public demo where no object storage is available (D-68). With S3 storage this table stays empty.
CREATE TABLE cv_blobs (
    storage_key  varchar(200) PRIMARY KEY,
    content_type varchar(100) NOT NULL,
    bytes        bytea        NOT NULL,
    created_at   timestamptz  NOT NULL DEFAULT now()
);
