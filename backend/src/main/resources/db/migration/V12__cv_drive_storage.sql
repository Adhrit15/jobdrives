-- CV files kept in the site owner's Google Drive instead of the database (D-82). A new CV is
-- always saved here first; a background job moves its bytes to Drive and then clears them.
ALTER TABLE cv_blobs ALTER COLUMN bytes DROP NOT NULL;
ALTER TABLE cv_blobs ADD COLUMN drive_file_id varchar(100);
ALTER TABLE cv_blobs ADD COLUMN move_attempts int NOT NULL DEFAULT 0;
ALTER TABLE cv_blobs ADD COLUMN next_move_at timestamptz NOT NULL DEFAULT now();
ALTER TABLE cv_blobs ADD CONSTRAINT cv_blobs_somewhere CHECK (bytes IS NOT NULL OR drive_file_id IS NOT NULL);
CREATE INDEX cv_blobs_to_move_idx ON cv_blobs (next_move_at) WHERE drive_file_id IS NULL;

-- The one Google account that stores CVs for the whole site. The token is encrypted with CONNECTOR_KEY.
CREATE TABLE cv_drive_connection (
    id           smallint     PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    account      varchar(254) NOT NULL,
    folder_id    varchar(100) NOT NULL,
    folder_url   varchar(300),
    token_enc    text         NOT NULL,
    connected_at timestamptz  NOT NULL,
    last_error   varchar(300)
);

-- Files whose CV was deleted: removed from Drive by the same job, retried until Google confirms.
CREATE TABLE cv_drive_trash (
    file_id     varchar(100) PRIMARY KEY,
    attempts    int          NOT NULL DEFAULT 0,
    next_try_at timestamptz  NOT NULL DEFAULT now()
);
