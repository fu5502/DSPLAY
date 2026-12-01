CREATE TABLE meta_works_cache (
    provider     TEXT NOT NULL,
    kind         TEXT NOT NULL,
    external_id  TEXT NOT NULL,
    lang         TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    status       TEXT NOT NULL DEFAULT '',
    release_date TEXT NOT NULL DEFAULT '',
    fetched_at   INTEGER NOT NULL,
    expires_at   INTEGER NOT NULL,
    PRIMARY KEY (provider, kind, external_id, lang)
);

CREATE TABLE meta_seasons_cache (
    provider      TEXT NOT NULL,
    external_id   TEXT NOT NULL,
    season_number INTEGER NOT NULL,
    lang          TEXT NOT NULL,
    payload_json  TEXT NOT NULL,
    fetched_at    INTEGER NOT NULL,
    expires_at    INTEGER NOT NULL,
    PRIMARY KEY (provider, external_id, season_number, lang)
);

CREATE TABLE meta_people_cache (
    provider     TEXT NOT NULL,
    person_id    TEXT NOT NULL,
    name         TEXT NOT NULL,
    profile_path TEXT NOT NULL DEFAULT '',
    extra_json   TEXT NOT NULL DEFAULT '{}',
    fetched_at   INTEGER NOT NULL,
    expires_at   INTEGER NOT NULL,
    PRIMARY KEY (provider, person_id)
);

CREATE TABLE meta_search_cache (
    cache_key    TEXT PRIMARY KEY,
    provider     TEXT NOT NULL,
    kind         TEXT NOT NULL,
    query        TEXT NOT NULL,
    year         INTEGER NOT NULL DEFAULT 0,
    lang         TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    fetched_at   INTEGER NOT NULL,
    expires_at   INTEGER NOT NULL
);

CREATE TABLE work_id_links (
    kind           TEXT NOT NULL,
    provider       TEXT NOT NULL,
    external_id    TEXT NOT NULL,
    canonical_key  TEXT NOT NULL,
    implied_season INTEGER NOT NULL DEFAULT 0,
    updated_at     INTEGER NOT NULL,
    PRIMARY KEY (kind, provider, external_id)
);

CREATE TABLE subtitle_search_cache (
    cache_key    TEXT PRIMARY KEY,
    payload_json TEXT NOT NULL,
    fetched_at   INTEGER NOT NULL,
    expires_at   INTEGER NOT NULL
);

CREATE TABLE subtitle_file_cache (
    cache_key    TEXT PRIMARY KEY,
    provider     TEXT NOT NULL,
    filename     TEXT NOT NULL,
    format       TEXT NOT NULL,
    language     TEXT NOT NULL,
    sha256       TEXT NOT NULL,
    content_utf8 TEXT NOT NULL,
    fetched_at   INTEGER NOT NULL,
    expires_at   INTEGER NOT NULL
);

CREATE TABLE danmaku_search_cache (
    cache_key    TEXT PRIMARY KEY,
    payload_json TEXT NOT NULL,
    fetched_at   INTEGER NOT NULL,
    expires_at   INTEGER NOT NULL
);

CREATE TABLE danmaku_comment_cache (
    cache_key      TEXT PRIMARY KEY,
    episode_id     TEXT NOT NULL,
    source_url     TEXT NOT NULL DEFAULT '',
    video_duration REAL NOT NULL DEFAULT 0,
    comment_count  INTEGER NOT NULL DEFAULT 0,
    payload_json   TEXT NOT NULL,
    fetched_at     INTEGER NOT NULL,
    expires_at     INTEGER NOT NULL
);

CREATE INDEX idx_meta_works_expires ON meta_works_cache(expires_at);
CREATE INDEX idx_meta_seasons_expires ON meta_seasons_cache(expires_at);
CREATE INDEX idx_meta_people_expires ON meta_people_cache(expires_at);
CREATE INDEX idx_meta_search_expires ON meta_search_cache(expires_at);
CREATE INDEX idx_work_id_links_canonical ON work_id_links(canonical_key);
CREATE INDEX idx_subtitle_search_cache_exp ON subtitle_search_cache(expires_at);
CREATE INDEX idx_subtitle_file_cache_exp ON subtitle_file_cache(expires_at);
CREATE INDEX idx_danmaku_search_cache_exp ON danmaku_search_cache(expires_at);
CREATE INDEX idx_danmaku_comment_cache_exp ON danmaku_comment_cache(expires_at);
