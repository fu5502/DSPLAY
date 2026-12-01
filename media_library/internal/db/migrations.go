package db

import (
	_ "embed"
	"fmt"
)

//go:embed account_schema.sql
var accountSchema string

func (s *Store) runMigrations() error {
	tx, err := s.db.Begin()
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
	case 11:
		return tx.Commit()
	case 0:
	default:
		return fmt.Errorf("schema v%d requires a separate fresh data directory for the account server", version)
	}
	if _, err = tx.Exec(accountSchema); err != nil {
		return err
	}
	if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (11,'account_local_first',?)", s.NowMs()); err != nil {
		return err
	}
	return tx.Commit()
}

// SchemaVersion returns the highest applied migration version, or 0 if none.
func (s *Store) SchemaVersion() (int, error) {
	var v int
	if err := s.ReadDB().QueryRow(`SELECT COALESCE(MAX(version), 0) FROM schema_migrations`).Scan(&v); err != nil {
		return 0, err
	}
	return v, nil
}
