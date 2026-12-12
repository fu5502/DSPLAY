package db

import (
	"database/sql"
	_ "embed"
	"fmt"
	"strings"
)

//go:embed account_schema.sql
var accountSchema string

//go:embed drive_schema.sql
var driveSchema string

//go:embed crash_schema.sql
var crashSchema string

//go:embed email_schema.sql
var emailSchema string

// applyEmailSchema adds the optional email-verification state used by the
// registration and password-reset flows.
func applyEmailSchema(tx *sql.Tx) error {
	if err := ensureColumnTx(tx, "accounts", "email_verified", `ALTER TABLE accounts ADD COLUMN email_verified INTEGER NOT NULL DEFAULT 0`); err != nil {
		return err
	}
	_, err := tx.Exec(emailSchema)
	return err
}

func ensureColumnTx(tx *sql.Tx, table, column, alterStmt string) error {	rows, err := tx.Query(`PRAGMA table_info(` + table + `)`)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var (
			cid     int
			name    string
			colType string
			notNull int
			dflt    sql.NullString
			pk      int
		)
		if err := rows.Scan(&cid, &name, &colType, &notNull, &dflt, &pk); err != nil {
			return err
		}
		if strings.EqualFold(name, column) {
			return nil
		}
	}
	if err := rows.Err(); err != nil {
		return err
	}
	_, err = tx.Exec(alterStmt)
	return err
}

// applyAuthorizationKinds rebuilds account_library_records with `authorization`
// added to the kind whitelist. Clients upload the server token that a signed-in
// account already holds, so a sync does not ask for it again on another device;
// the old CHECK constraint rejected that kind and failed the whole batch.
func applyAuthorizationKinds(tx *sql.Tx) error {
	if _, err := tx.Exec(`CREATE TABLE account_library_records_new (
		revision INTEGER PRIMARY KEY AUTOINCREMENT,
		account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
		kind TEXT NOT NULL CHECK(kind IN ('media','mount','range','folder','credential','iptv','connection','authorization')),
		entity_key TEXT NOT NULL,
		digest TEXT NOT NULL,
		source_count INTEGER NOT NULL DEFAULT 0 CHECK(source_count>=0),
		ciphertext TEXT NOT NULL,
		deleted INTEGER NOT NULL CHECK(kind <> 'media' OR deleted=0),
		updated_at INTEGER NOT NULL DEFAULT 0,
		updated_by_device_id TEXT NOT NULL DEFAULT '',
		UNIQUE(account_id, kind, entity_key))`); err != nil {
		return err
	}
	if _, err := tx.Exec(`INSERT INTO account_library_records_new
		(revision,account_id,kind,entity_key,digest,source_count,ciphertext,deleted,updated_at,updated_by_device_id)
		SELECT revision,account_id,kind,entity_key,digest,source_count,ciphertext,deleted,updated_at,updated_by_device_id
		FROM account_library_records`); err != nil {
		return err
	}
	if _, err := tx.Exec(`DROP TABLE account_library_records`); err != nil {
		return err
	}
	if _, err := tx.Exec(`ALTER TABLE account_library_records_new RENAME TO account_library_records`); err != nil {
		return err
	}
	_, err := tx.Exec(`CREATE INDEX IF NOT EXISTS idx_account_library_updated ON account_library_records(account_id, updated_at DESC)`)
	return err
}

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
	case 17:
		// Already at the current schema; nothing to migrate.
		return tx.Commit()
	case 16:
		if err = applyAuthorizationKinds(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (17,'account_library_authorization',?)", s.NowMs()); err != nil {
			return err
		}
		return tx.Commit()
	case 15:
		if err = applyEmailSchema(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (16,'email_auth',?)", s.NowMs()); err != nil {
			return err
		}
		if err = applyAuthorizationKinds(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (17,'account_library_authorization',?)", s.NowMs()); err != nil {
			return err
		}
		return tx.Commit()
	case 14:
		if _, err = tx.Exec(crashSchema); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (15,'crash_reports_and_symbols',?)", s.NowMs()); err != nil {
			return err
		}
		if err = applyEmailSchema(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (16,'email_auth',?)", s.NowMs()); err != nil {
			return err
		}
		if err = applyAuthorizationKinds(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (17,'account_library_authorization',?)", s.NowMs()); err != nil {
			return err
		}
		return tx.Commit()
	case 13:
		if _, err = tx.Exec("DROP TABLE IF EXISTS drive_accounts"); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (14,'stateless_oauth_drives',?)", s.NowMs()); err != nil {
			return err
		}
		if _, err = tx.Exec(crashSchema); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (15,'crash_reports_and_symbols',?)", s.NowMs()); err != nil {
			return err
		}
		if err = applyEmailSchema(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (16,'email_auth',?)", s.NowMs()); err != nil {
			return err
		}
		if err = applyAuthorizationKinds(tx); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (17,'account_library_authorization',?)", s.NowMs()); err != nil {
			return err
		}
		return tx.Commit()
	case 12:
		// Existing databases only need the drive tables and crash tables.
	case 11:
		for _, spec := range []struct {
			table, column, stmt string
		}{
			{"devices", "last_sync_at", `ALTER TABLE devices ADD COLUMN last_sync_at INTEGER`},
			{"devices", "last_library_pull_at", `ALTER TABLE devices ADD COLUMN last_library_pull_at INTEGER`},
			{"devices", "last_library_push_at", `ALTER TABLE devices ADD COLUMN last_library_push_at INTEGER`},
			{"devices", "last_library_revision", `ALTER TABLE devices ADD COLUMN last_library_revision INTEGER NOT NULL DEFAULT 0`},
			{"devices", "last_state_sync_at", `ALTER TABLE devices ADD COLUMN last_state_sync_at INTEGER`},
			{"devices", "last_change_seq", `ALTER TABLE devices ADD COLUMN last_change_seq INTEGER NOT NULL DEFAULT 0`},
			{"account_library_records", "updated_at", `ALTER TABLE account_library_records ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0`},
			{"account_library_records", "updated_by_device_id", `ALTER TABLE account_library_records ADD COLUMN updated_by_device_id TEXT NOT NULL DEFAULT ''`},
			{"change_log", "device_id", `ALTER TABLE change_log ADD COLUMN device_id TEXT NOT NULL DEFAULT ''`},
		} {
			if err := ensureColumnTx(tx, spec.table, spec.column, spec.stmt); err != nil {
				return err
			}
		}
		if _, err = tx.Exec(`CREATE INDEX IF NOT EXISTS idx_account_library_updated ON account_library_records(account_id, updated_at DESC)`); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (12,'user_sync_telemetry',?)", s.NowMs()); err != nil {
			return err
		}
	case 0:
		if _, err = tx.Exec(accountSchema); err != nil {
			return err
		}
		if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (12,'user_sync_telemetry',?)", s.NowMs()); err != nil {
			return err
		}
	default:
		return fmt.Errorf("schema v%d requires a separate fresh data directory for the account server", version)
	}
	if _, err = tx.Exec(driveSchema); err != nil {
		return err
	}
	if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (14,'stateless_oauth_drives',?)", s.NowMs()); err != nil {
		return err
	}
	if _, err = tx.Exec(crashSchema); err != nil {
		return err
	}
	if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (15,'crash_reports_and_symbols',?)", s.NowMs()); err != nil {
		return err
	}
	if err = applyEmailSchema(tx); err != nil {
		return err
	}
	if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (16,'email_auth',?)", s.NowMs()); err != nil {
		return err
	}
	if err = applyAuthorizationKinds(tx); err != nil {
		return err
	}
	if _, err = tx.Exec("INSERT INTO schema_migrations VALUES (17,'account_library_authorization',?)", s.NowMs()); err != nil {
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
