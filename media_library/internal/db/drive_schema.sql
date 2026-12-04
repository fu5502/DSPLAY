CREATE TABLE IF NOT EXISTS drive_apps (
    provider TEXT PRIMARY KEY, settings TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS drive_logins (
    id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    provider TEXT NOT NULL, state TEXT NOT NULL UNIQUE, verifier TEXT NOT NULL,
    status TEXT NOT NULL, expires INTEGER NOT NULL, result TEXT NOT NULL DEFAULT '',
    nonce TEXT NOT NULL DEFAULT '', expected TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_drive_logins_expires ON drive_logins(expires);
