CREATE TABLE IF NOT EXISTS crash_events (
    id               TEXT PRIMARY KEY,
    event_id         TEXT NOT NULL UNIQUE,
    fingerprint      TEXT NOT NULL,
    level            TEXT NOT NULL DEFAULT 'error',
    sdk_platform     TEXT NOT NULL DEFAULT '',
    platform         TEXT NOT NULL DEFAULT 'unknown',
    is_tv            INTEGER NOT NULL DEFAULT 0,
    is_native        INTEGER NOT NULL DEFAULT 0,
    handled          INTEGER NOT NULL DEFAULT 0,
    release          TEXT NOT NULL DEFAULT '',
    dist             TEXT NOT NULL DEFAULT '',
    environment      TEXT NOT NULL DEFAULT '',
    app_version      TEXT NOT NULL DEFAULT '',
    os_version       TEXT NOT NULL DEFAULT '',
    device_name      TEXT NOT NULL DEFAULT '',
    title            TEXT NOT NULL DEFAULT '',
    subtitle         TEXT NOT NULL DEFAULT '',
    culprit          TEXT NOT NULL DEFAULT '',
    client_ip        TEXT NOT NULL DEFAULT '',
    symbolicated     INTEGER NOT NULL DEFAULT 0,
    symbol_debug_ids TEXT NOT NULL DEFAULT '',
    size_bytes       INTEGER NOT NULL DEFAULT 0,
    raw_event_json   TEXT NOT NULL,
    parsed_json      TEXT NOT NULL,
    occurred_at      INTEGER NOT NULL,
    created_date     TEXT NOT NULL,
    created_at       INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_crash_events_created_at ON crash_events(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_crash_events_fingerprint ON crash_events(fingerprint, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_crash_events_platform ON crash_events(platform, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_crash_events_release ON crash_events(release, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_crash_events_native ON crash_events(is_native, created_at DESC);

CREATE TABLE IF NOT EXISTS crash_symbols (
    id         TEXT PRIMARY KEY,
    release    TEXT NOT NULL DEFAULT '',
    dist       TEXT NOT NULL DEFAULT '',
    platform   TEXT NOT NULL DEFAULT '',
    arch       TEXT NOT NULL DEFAULT '',
    kind       TEXT NOT NULL DEFAULT 'elf',
    debug_id   TEXT NOT NULL DEFAULT '',
    code_id    TEXT NOT NULL DEFAULT '',
    filename   TEXT NOT NULL,
    file_path  TEXT NOT NULL,
    sha256     TEXT NOT NULL,
    size_bytes INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_crash_symbols_debug_id ON crash_symbols(debug_id);
CREATE INDEX IF NOT EXISTS idx_crash_symbols_code_id ON crash_symbols(code_id);
CREATE INDEX IF NOT EXISTS idx_crash_symbols_release ON crash_symbols(release, dist);
