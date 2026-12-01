package db

import (
	"database/sql"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"ttplay/media_library/internal/vault"

	_ "modernc.org/sqlite"
)

type Store struct {
	db       *sql.DB
	rdb      *sql.DB
	cacheDB  *sql.DB
	cacheRDB *sql.DB
	logsDB   *sql.DB
	logsRDB  *sql.DB
	dbPath   string
	dataDir  string
	vault    *vault.Vault
	metaMu   sync.Mutex

	// In-memory cache of server_settings (see store_settings.go).
	settingsMu       sync.RWMutex
	settingsCache    map[string]string
	settingsSnapshot *ServerSettings
	settingsGen      uint64
}

// readPoolSize bounds concurrent read connections for core and cache databases.
const (
	readPoolSize     = 6
	logsReadPoolSize = 2
)

func openSQLiteWriter(dbPath string) (*sql.DB, error) {
	sqlDB, err := sql.Open("sqlite", dbPath)
	if err != nil {
		return nil, fmt.Errorf("open sqlite %s: %w", filepath.Base(dbPath), err)
	}
	sqlDB.SetMaxOpenConns(1)
	for _, pragma := range []string{
		`PRAGMA journal_mode = WAL`,
		`PRAGMA busy_timeout = 5000`,
		`PRAGMA synchronous = NORMAL`,
		`PRAGMA foreign_keys = ON`,
	} {
		if _, err := sqlDB.Exec(pragma); err != nil {
			_ = sqlDB.Close()
			return nil, fmt.Errorf("exec %s on %s: %w", pragma, filepath.Base(dbPath), err)
		}
	}
	return sqlDB, nil
}

func openSQLiteReader(dbPath string, poolSize int) (*sql.DB, error) {
	readDB, err := sql.Open("sqlite", dbPath+"?_pragma=busy_timeout(5000)&_pragma=query_only(1)&_pragma=foreign_keys(ON)")
	if err != nil {
		return nil, fmt.Errorf("open sqlite read pool %s: %w", filepath.Base(dbPath), err)
	}
	readDB.SetMaxOpenConns(poolSize)
	readDB.SetMaxIdleConns(poolSize)
	readDB.SetConnMaxIdleTime(5 * time.Minute)
	if err := readDB.Ping(); err != nil {
		_ = readDB.Close()
		return nil, fmt.Errorf("ping sqlite read pool %s: %w", filepath.Base(dbPath), err)
	}
	return readDB, nil
}

func Open(dataDir string, v *vault.Vault) (*Store, error) {
	if err := os.MkdirAll(dataDir, 0o755); err != nil {
		return nil, fmt.Errorf("create data dir: %w", err)
	}
	corePath := filepath.Join(dataDir, "library.db")
	cachePath := filepath.Join(dataDir, "cache.db")
	logsPath := filepath.Join(dataDir, "logs.db")

	s := &Store{
		dbPath:  corePath,
		dataDir: dataDir,
		vault:   v,
	}
	closeOnErr := func(err error) (*Store, error) {
		_ = s.Close()
		return nil, err
	}

	var err error
	if s.db, err = openSQLiteWriter(corePath); err != nil {
		return closeOnErr(err)
	}
	if s.cacheDB, err = openSQLiteWriter(cachePath); err != nil {
		return closeOnErr(err)
	}
	if s.logsDB, err = openSQLiteWriter(logsPath); err != nil {
		return closeOnErr(err)
	}

	if err := s.runMigrations(); err != nil {
		return closeOnErr(err)
	}
	s.Optimize()

	if s.rdb, err = openSQLiteReader(corePath, readPoolSize); err != nil {
		return closeOnErr(err)
	}
	if s.cacheRDB, err = openSQLiteReader(cachePath, readPoolSize); err != nil {
		return closeOnErr(err)
	}
	if s.logsRDB, err = openSQLiteReader(logsPath, logsReadPoolSize); err != nil {
		return closeOnErr(err)
	}
	return s, nil
}

func (s *Store) Close() error {
	var firstErr error
	for _, conn := range []*sql.DB{s.logsRDB, s.logsDB, s.cacheRDB, s.cacheDB, s.rdb, s.db} {
		if conn == nil {
			continue
		}
		if err := conn.Close(); err != nil && firstErr == nil {
			firstErr = err
		}
	}
	return firstErr
}

// DB returns the single writer connection for the core account/sync database (`library.db`).
func (s *Store) DB() *sql.DB {
	return s.db
}

// ReadDB returns the read-only connection pool for the core account/sync database (`library.db`).
func (s *Store) ReadDB() *sql.DB {
	if s.rdb != nil {
		return s.rdb
	}
	return s.db
}

// CacheDB returns the single writer connection for the disposable public cache database (`cache.db`).
func (s *Store) CacheDB() *sql.DB {
	if s.cacheDB != nil {
		return s.cacheDB
	}
	return s.db
}

// CacheReadDB returns the read-only connection pool for the disposable public cache database (`cache.db`).
func (s *Store) CacheReadDB() *sql.DB {
	if s.cacheRDB != nil {
		return s.cacheRDB
	}
	return s.CacheDB()
}

// LogsDB returns the single writer connection for the client diagnostics log database (`logs.db`).
func (s *Store) LogsDB() *sql.DB {
	if s.logsDB != nil {
		return s.logsDB
	}
	return s.db
}

// LogsReadDB returns the read-only connection pool for the client diagnostics log database (`logs.db`).
func (s *Store) LogsReadDB() *sql.DB {
	if s.logsRDB != nil {
		return s.logsRDB
	}
	return s.LogsDB()
}

func (s *Store) DataDir() string {
	return s.dataDir
}

func (s *Store) Vault() *vault.Vault {
	return s.vault
}

func (s *Store) NowMs() int64 {
	return time.Now().UnixMilli()
}

// Optimize refreshes SQLite planner statistics (bounded cost) across all store databases.
func (s *Store) Optimize() {
	for _, conn := range []*sql.DB{s.db, s.cacheDB, s.logsDB} {
		if conn == nil {
			continue
		}
		_, _ = conn.Exec(`PRAGMA analysis_limit = 1000`)
		_, _ = conn.Exec(`PRAGMA optimize = 0x10002`)
	}
}

func SortTitleFor(title string) string {
	lower := strings.ToLower(strings.TrimSpace(title))
	for _, prefix := range []string{"the ", "a ", "an "} {
		if strings.HasPrefix(lower, prefix) && len(lower) > len(prefix) {
			return strings.TrimSpace(lower[len(prefix):])
		}
	}
	return lower
}
