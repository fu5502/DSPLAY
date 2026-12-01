package db

import (
	"os"
	"path/filepath"
	"testing"

	"ttplay/media_library/internal/vault"
)

func openTestStore(t *testing.T) *Store {
	t.Helper()
	dir := t.TempDir()
	v, err := vault.Open(dir, "")
	if err != nil {
		t.Fatalf("open vault: %v", err)
	}
	s, err := Open(dir, v)
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })
	return s
}

func TestMigrationsIdempotencyAndAllTables(t *testing.T) {
	dir := t.TempDir()
	v, err := vault.Open(dir, "")
	if err != nil {
		t.Fatalf("open vault: %v", err)
	}
	s1, err := Open(dir, v)
	if err != nil {
		t.Fatalf("first open: %v", err)
	}
	for _, file := range []string{"library.db", "cache.db", "logs.db"} {
		if _, err := os.Stat(filepath.Join(dir, file)); err != nil {
			t.Fatalf("expected %s file: %v", file, err)
		}
	}
	ver, err := s1.SchemaVersion()
	if err != nil || ver != CoreSchemaVersion {
		_ = s1.Close()
		t.Fatalf("schema version = %d, err = %v, want %d", ver, err, CoreSchemaVersion)
	}
	_ = s1.Close()

	// Reopening must be idempotent without failing on existing tables/indexes.
	s2, err := Open(dir, v)
	if err != nil {
		t.Fatalf("second open: %v", err)
	}
	defer s2.Close()
	ver2, err := s2.SchemaVersion()
	if err != nil || ver2 != CoreSchemaVersion {
		t.Fatalf("schema version on reopen = %d, err = %v, want %d", ver2, err, CoreSchemaVersion)
	}

	coreTables := []string{
		"schema_migrations",
		"platform_admins", "admin_sessions", "server_settings", "invite_codes", "audit_logs",
		"accounts", "account_key_wraps", "devices", "sessions", "qr_login_sessions",
		"account_library_records", "watch_progress", "favorites",
		"sync_kv", "lists", "list_entries", "change_log",
	}
	cacheTables := []string{
		"schema_migrations",
		"meta_works_cache", "meta_seasons_cache", "meta_people_cache", "meta_search_cache",
		"work_id_links",
		"subtitle_search_cache", "subtitle_file_cache",
		"danmaku_search_cache", "danmaku_comment_cache",
	}
	logsTables := []string{
		"schema_migrations",
		"client_logs",
	}
	var stale int
	if err := s2.ReadDB().QueryRow("SELECT COUNT(*) FROM sqlite_master WHERE name IN ('sources','media_items','identify_queue','account_login_tickets','meta_works_cache','client_logs')").Scan(&stale); err != nil || stale != 0 {
		t.Fatal("obsolete or misplaced core schema", stale, err)
	}
	for _, tbl := range coreTables {
		var name string
		if err := s2.ReadDB().QueryRow(`SELECT name FROM sqlite_master WHERE type='table' AND name = ?`, tbl).Scan(&name); err != nil {
			t.Fatalf("missing core table %s: %v", tbl, err)
		}
	}
	for _, tbl := range cacheTables {
		var name string
		if err := s2.CacheReadDB().QueryRow(`SELECT name FROM sqlite_master WHERE type='table' AND name = ?`, tbl).Scan(&name); err != nil {
			t.Fatalf("missing cache table %s: %v", tbl, err)
		}
	}
	for _, tbl := range logsTables {
		var name string
		if err := s2.LogsReadDB().QueryRow(`SELECT name FROM sqlite_master WHERE type='table' AND name = ?`, tbl).Scan(&name); err != nil {
			t.Fatalf("missing logs table %s: %v", tbl, err)
		}
	}

	// Verify the identity and revision columns used by private account sync.
	for _, checkSQL := range []string{
		`SELECT account_id,device_id FROM sessions LIMIT 0`,
		`SELECT recovery_salt, recovery_hash FROM accounts LIMIT 0`,
		`SELECT poll_secret_hash FROM qr_login_sessions LIMIT 0`,
		`SELECT revision,entity_key,digest,deleted FROM account_library_records LIMIT 0`,
	} {
		if _, err := s2.ReadDB().Exec(checkSQL); err != nil {
			t.Fatalf("account schema column check failed (%s): %v", checkSQL, err)
		}
	}
}

func TestSettingsEncryptionAndInspectableTablesAllowlist(t *testing.T) {
	s := openTestStore(t)

	apiKey := "v3-secret-tmdb-key-9988"
	regMode := RegistrationModeInvite
	minProto := 2
	updated, err := s.UpdateServerSettings(ServerSettingsUpdate{
		TmdbAPIKey:         &apiKey,
		RegistrationMode:   &regMode,
		MinProtocolVersion: &minProto,
	})
	if err != nil {
		t.Fatalf("update settings: %v", err)
	}
	if !updated.TmdbAPIKeySet || updated.TmdbAPIKey != apiKey || updated.TmdbAPIKeyMasked != "****9988" {
		t.Fatalf("unexpected tmdb key state: %+v", updated)
	}
	if updated.ServerName != DefaultServerName || updated.RegistrationMode != RegistrationModeInvite || updated.MinProtocolVersion != 2 {
		t.Fatalf("unexpected v1 settings: %+v", updated)
	}

	rawStored := s.GetSetting("tmdb_api_key_enc", "")
	if rawStored == "" || rawStored == apiKey {
		t.Fatalf("tmdb_api_key_enc was not encrypted: %q", rawStored)
	}

	// Reject invalid registration_mode or source_add_policy_json
	badMode := "everyone"
	if _, err := s.UpdateServerSettings(ServerSettingsUpdate{RegistrationMode: &badMode}); err == nil {
		t.Fatal("expected error for invalid registration_mode")
	}
	badPolicy := "not-json"
	if _, err := s.UpdateServerSettings(ServerSettingsUpdate{SourceAddPolicyJSON: &badPolicy}); err == nil {
		t.Fatal("expected error for invalid source_add_policy_json")
	}

	// Inspectable tables must only include public metadata tables (D8).
	tables, _, err := s.ListInspectableTables()
	if err != nil {
		t.Fatalf("list inspectable tables: %v", err)
	}
	if len(tables) != 7 {
		t.Fatalf("expected 7 public inspectable tables, got %d", len(tables))
	}
	for _, tbl := range tables {
		if tbl.Group != "cache" && tbl.Group != "link" {
			t.Fatalf("unexpected inspectable table group: %+v", tbl)
		}
	}
	for _, forbidden := range []string{"media_items", "media_files", "accounts", "sources", "source_credentials"} {
		if _, err := s.QueryInspectableTable(t.Context(), forbidden, "", 10, 0, false); err == nil {
			t.Fatalf("querying private table %q must fail", forbidden)
		}
	}
}

func TestDisposableCacheAndLogsRebuildPreservesCore(t *testing.T) {
	dir := t.TempDir()
	v, err := vault.Open(dir, "")
	if err != nil {
		t.Fatalf("open vault: %v", err)
	}
	s1, err := Open(dir, v)
	if err != nil {
		t.Fatalf("first open: %v", err)
	}
	if err := s1.SetSetting("server_name", "TTPlay Split Test"); err != nil {
		t.Fatalf("set core setting: %v", err)
	}
	if _, err := s1.CacheDB().Exec(`INSERT INTO meta_search_cache(cache_key,provider,kind,query,year,lang,payload_json,fetched_at,expires_at) VALUES ('k1','tmdb','movie','test',2024,'zh-CN','[]',1,100)`); err != nil {
		t.Fatalf("insert cache row: %v", err)
	}
	if _, err := s1.LogsDB().Exec(`INSERT INTO client_logs(id,content,created_date,created_at) VALUES ('log1','hello','2026-12-01',1)`); err != nil {
		t.Fatalf("insert log row: %v", err)
	}
	if err := s1.Close(); err != nil {
		t.Fatalf("close s1: %v", err)
	}

	// Remove disposable cache and logs databases completely; core library.db must reopen cleanly.
	for _, base := range []string{"cache.db", "logs.db"} {
		for _, suffix := range []string{"", "-wal", "-shm"} {
			_ = os.Remove(filepath.Join(dir, base+suffix))
		}
	}

	s2, err := Open(dir, v)
	if err != nil {
		t.Fatalf("reopen after cache/logs wipe: %v", err)
	}
	defer s2.Close()

	if got := s2.GetSetting("server_name", ""); got != "TTPlay Split Test" {
		t.Fatalf("core setting lost after cache/logs wipe: got %q", got)
	}
	var cacheCnt, logsCnt int
	if err := s2.CacheReadDB().QueryRow(`SELECT COUNT(*) FROM meta_search_cache`).Scan(&cacheCnt); err != nil || cacheCnt != 0 {
		t.Fatalf("expected recreated empty cache.db, cnt=%d err=%v", cacheCnt, err)
	}
	if err := s2.LogsReadDB().QueryRow(`SELECT COUNT(*) FROM client_logs`).Scan(&logsCnt); err != nil || logsCnt != 0 {
		t.Fatalf("expected recreated empty logs.db, cnt=%d err=%v", logsCnt, err)
	}
}
