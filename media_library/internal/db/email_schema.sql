CREATE TABLE IF NOT EXISTS email_codes (
    id         TEXT PRIMARY KEY,
    email      TEXT NOT NULL,
    purpose    TEXT NOT NULL,
    code_hash  TEXT NOT NULL,
    attempts   INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    consumed_at INTEGER
    );

CREATE INDEX IF NOT EXISTS idx_email_codes_lookup
    ON email_codes(email, purpose, created_at DESC);
