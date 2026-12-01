package db

import (
	"database/sql"
	_ "embed"
	"fmt"
)

const (
	CoreSchemaVersion  = 12
	CacheSchemaVersion = 1
	LogsSchemaVersion  = 1
)

//go:embed account_schema.sql
var accountSchema string

//go:embed cache_schema.sql
var cacheSchema string

//go:embed logs_schema.sql
var logsSchema string

func (s *Store) runMigrations() error {
	if err := s.initDatabaseSchema(s.db, "library.db", CoreSchemaVersion, "account_split_stores", accountSchema); err != nil {
		return err
	}
	if err := s.initDatabaseSchema(s.cacheDB, "cache.db", CacheSchemaVersion, "public_cache", cacheSchema); err != nil {
		return err
	}
	if err := s.initDatabaseSchema(s.logsDB, "logs.db", LogsSchemaVersion, "client_logs", logsSchema); err != nil {
		return err
	}
	return nil
}

func (s *Store) initDatabaseSchema(conn *sql.DB, label string, targetVersion int, name, ddl string) error {
	tx, err := conn.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err = tx.Exec("CREATE TABLE IF NOT EXISTS schema_migrations(version INTEGER PRIMARY KEY,name TEXT NOT NULL,applied_at INTEGER NOT NULL)"); err != nil {
		return err
	}
	var version int
	if err = tx.QueryRow("SELECT COALESCE(MAX(version),0) FROM schema_migrations").Scan(&version); err != nil {
		return err
	}
	switch version {
	case targetVersion:
		return tx.Commit()
	case 0:
	default:
		return fmt.Errorf("%s schema v%d requires a separate fresh data directory (expected v%d)", label, version, targetVersion)
	}
	if _, err = tx.Exec(ddl); err != nil {
		return fmt.Errorf("apply %s schema: %w", label, err)
	}
	if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (?,?,?)", targetVersion, name, s.NowMs()); err != nil {
		return err
	}
	return tx.Commit()
}

// SchemaVersion returns the highest applied migration version for the core database, or 0 if none.
func (s *Store) SchemaVersion() (int, error) {
	var v int
	if err := s.ReadDB().QueryRow(`SELECT COALESCE(MAX(version), 0) FROM schema_migrations`).Scan(&v); err != nil {
		return 0, err
	}
	return v, nil
}
