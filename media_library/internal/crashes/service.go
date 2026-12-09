package crashes

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"

	"io.github.fu5502/media_library/internal/db"
)

const (
	settingCrashIngestKey        = "crash_ingest_key"
	settingCrashSymbolTokenEnc   = "crash_symbol_upload_token_enc"
	shortIDAlphabet              = "abcdefghjkmnpqrstuvwxyz23456789"
	shortIDLen                   = 8
	maxAutoResymbolicatePerBatch = 100
)

var safeFilenameRe = regexp.MustCompile(`[^a-zA-Z0-9._-]+`)

// Service manages Sentry envelope ingestion, DWARF symbolication, crash grouping, and retention.
type Service struct {
	store  *db.Store
	nowFn  func() time.Time
	keysMu sync.Mutex
}

// NewService constructs a crash reporting service backed by store.
func NewService(store *db.Store) *Service {
	return &Service{
		store: store,
		nowFn: time.Now,
	}
}

// SetClock overrides the wall clock for deterministic testing.
func (s *Service) SetClock(fn func() time.Time) {
	if fn != nil {
		s.nowFn = fn
	}
}

func generateShortID() (string, error) {
	buf := make([]byte, shortIDLen)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	var out [shortIDLen]byte
	for i, b := range buf {
		out[i] = shortIDAlphabet[int(b)%len(shortIDAlphabet)]
	}
	return string(out[:]), nil
}

func randomHexBytes(n int) (string, error) {
	buf := make([]byte, n)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

// EnsureKeys returns (and lazily initializes) the Sentry ingest key and CI symbol upload token.
func (s *Service) EnsureKeys() (ingestKey, symbolToken string, err error) {
	if s == nil || s.store == nil {
		return "", "", fmt.Errorf("crash service unavailable")
	}
	s.keysMu.Lock()
	defer s.keysMu.Unlock()

	ingestKey = strings.TrimSpace(s.store.GetSetting(settingCrashIngestKey, ""))
	if ingestKey == "" {
		ingestKey, err = randomHexBytes(16)
		if err != nil {
			return "", "", fmt.Errorf("generate crash ingest key: %w", err)
		}
		if err := s.store.SetSetting(settingCrashIngestKey, ingestKey); err != nil {
			return "", "", fmt.Errorf("save crash ingest key: %w", err)
		}
	}

	encTok := strings.TrimSpace(s.store.GetSetting(settingCrashSymbolTokenEnc, ""))
	if encTok != "" && s.store.Vault() != nil {
		if plain, openErr := s.store.Vault().Open(encTok); openErr == nil {
			symbolToken = strings.TrimSpace(plain)
		}
	}
	if symbolToken == "" {
		symbolToken, err = randomHexBytes(24)
		if err != nil {
			return "", "", fmt.Errorf("generate symbol upload token: %w", err)
		}
		if s.store.Vault() != nil {
			sealed, sealErr := s.store.Vault().Seal(symbolToken)
			if sealErr != nil {
				return "", "", fmt.Errorf("seal symbol upload token: %w", sealErr)
			}
			if err := s.store.SetSetting(settingCrashSymbolTokenEnc, sealed); err != nil {
				return "", "", fmt.Errorf("save symbol upload token: %w", err)
			}
		} else {
			if err := s.store.SetSetting(settingCrashSymbolTokenEnc, symbolToken); err != nil {
				return "", "", fmt.Errorf("save symbol upload token: %w", err)
			}
		}
	}

	return ingestKey, symbolToken, nil
}

// RotateKeys regenerates the ingest key, symbol upload token, or both.
func (s *Service) RotateKeys(target string) (ingestKey, symbolToken string, err error) {
	ingestKey, symbolToken, err = s.EnsureKeys()
	if err != nil {
		return "", "", err
	}
	s.keysMu.Lock()
	defer s.keysMu.Unlock()

	switch strings.ToLower(strings.TrimSpace(target)) {
	case "", "both":
		target = "both"
	case "ingest", "symbol":
	default:
		return "", "", fmt.Errorf("%w: invalid rotate target %q (expected ingest, symbol, or both)", db.ErrInvalidInput, target)
	}

	if target == "ingest" || target == "both" {
		newKey, gErr := randomHexBytes(16)
		if gErr != nil {
			return "", "", gErr
		}
		if err := s.store.SetSetting(settingCrashIngestKey, newKey); err != nil {
			return "", "", err
		}
		ingestKey = newKey
	}
	if target == "symbol" || target == "both" {
		newTok, gErr := randomHexBytes(24)
		if gErr != nil {
			return "", "", gErr
		}
		if s.store.Vault() != nil {
			sealed, sealErr := s.store.Vault().Seal(newTok)
			if sealErr != nil {
				return "", "", sealErr
			}
			if err := s.store.SetSetting(settingCrashSymbolTokenEnc, sealed); err != nil {
				return "", "", err
			}
		} else {
			if err := s.store.SetSetting(settingCrashSymbolTokenEnc, newTok); err != nil {
				return "", "", err
			}
		}
		symbolToken = newTok
	}
	return ingestKey, symbolToken, nil
}

func (s *Service) ValidateIngestKey(candidate string) bool {
	trimmed := strings.TrimSpace(candidate)
	if trimmed == "" {
		return false
	}
	ingestKey, _, err := s.EnsureKeys()
	if err != nil || ingestKey == "" {
		return false
	}
	return subtle.ConstantTimeCompare([]byte(trimmed), []byte(ingestKey)) == 1
}

func (s *Service) ValidateSymbolToken(candidate string) bool {
	trimmed := strings.TrimSpace(candidate)
	if trimmed == "" {
		return false
	}
	_, tok, err := s.EnsureKeys()
	if err != nil || tok == "" {
		return false
	}
	return subtle.ConstantTimeCompare([]byte(trimmed), []byte(tok)) == 1
}

// IngestEnvelope parses a Sentry envelope, runs automatic symbolication, persists the event, and enforces retention.
func (s *Service) IngestEnvelope(projectID string, raw []byte, clientIP string) (eventID string, stored bool, err error) {
	if s == nil || s.store == nil {
		return "", false, fmt.Errorf("crash service unavailable")
	}
	if len(raw) > MaxEnvelopeBytes {
		return "", false, ErrPayloadTooLarge
	}

	env, err := ParseEnvelope(raw)
	if err != nil {
		return "", false, err
	}

	fallbackID := strings.TrimSpace(env.Header.EventID)
	if len(env.EventJSON) == 0 {
		if fallbackID != "" {
			return NormalizeEventID(fallbackID), false, nil
		}
		return NormalizeEventID(""), false, nil
	}

	now := s.nowFn()
	ev, err := ParseEventJSON(env.EventJSON, fallbackID, now)
	if err != nil {
		return "", false, err
	}
	ev.Attachments = env.Attachments

	symbols, _ := s.loadMatchingSymbols(ev.Release, ev.Dist)
	SymbolicateEvent(ev, symbols)

	parsedBytes, err := json.Marshal(ev)
	if err != nil {
		return "", false, fmt.Errorf("marshal parsed crash event: %w", err)
	}

	nowMs := now.UnixMilli()
	createdDate := time.UnixMilli(ev.OccurredAt).In(now.Location()).Format("2006-01-02")
	isTVInt := boolToInt(ev.IsTV)
	isNativeInt := boolToInt(ev.IsNative)
	handledInt := boolToInt(ev.Handled)
	symInt := boolToInt(ev.Symbolicated)
	debugIDsCSV := strings.Join(ev.SymbolDebugIDs, ",")

	var shortID string
	for attempt := 0; attempt < 5; attempt++ {
		shortID, err = generateShortID()
		if err != nil {
			return "", false, fmt.Errorf("generate crash id: %w", err)
		}
		res, execErr := s.store.DB().Exec(`
			INSERT INTO crash_events (
				id, event_id, fingerprint, level, sdk_platform, platform,
				is_tv, is_native, handled, release, dist, environment,
				app_version, os_version, device_name, title, subtitle, culprit,
				client_ip, symbolicated, symbol_debug_ids, size_bytes,
				raw_event_json, parsed_json, occurred_at, created_date, created_at
			) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
			ON CONFLICT(event_id) DO NOTHING`,
			shortID, ev.EventID, ev.Fingerprint, ev.Level, ev.SDKPlatform, ev.Platform,
			isTVInt, isNativeInt, handledInt, ev.Release, ev.Dist, ev.Environment,
			ev.AppVersion, ev.OSVersion, ev.DeviceName, ev.Title, ev.Subtitle, ev.Culprit,
			truncateRunes(strings.TrimSpace(clientIP), 64), symInt, debugIDsCSV, len(env.EventJSON),
			string(env.EventJSON), string(parsedBytes), ev.OccurredAt, createdDate, nowMs,
		)
		if execErr == nil {
			n, _ := res.RowsAffected()
			_ = s.EnforceRetention()
			return ev.EventID, n > 0, nil
		}
		if !strings.Contains(strings.ToLower(execErr.Error()), "crash_events.id") &&
			!strings.Contains(strings.ToLower(execErr.Error()), "primary key") {
			return "", false, fmt.Errorf("insert crash event: %w", execErr)
		}
	}
	return "", false, fmt.Errorf("insert crash event after retries")
}

// GetConfig returns DSN ingest config and crash statistics for the Admin UI.
func (s *Service) GetConfig(revealToken bool) (*CrashConfig, error) {
	ingestKey, symTok, err := s.EnsureKeys()
	if err != nil {
		return nil, err
	}
	stats, err := s.GetStats()
	if err != nil {
		return nil, err
	}
	cfg := &CrashConfig{
		ProjectID:        DefaultProjectID,
		IngestKey:        ingestKey,
		SymbolTokenSet:   symTok != "",
		SymbolTokenMask:  db.MaskSecret(symTok),
		RetentionDays:    RetentionDays,
		MaxRetainedCount: MaxRetainedEvents,
		Stats:            stats,
	}
	if revealToken {
		cfg.SymbolToken = symTok
	}
	return cfg, nil
}

// GetStats returns aggregate counts across crash_events and crash_symbols.
func (s *Service) GetStats() (CrashStats, error) {
	var stats CrashStats
	if s == nil || s.store == nil {
		return stats, fmt.Errorf("crash service unavailable")
	}
	cutoff24h := s.nowFn().UnixMilli() - 24*60*60*1000
	rdb := s.store.ReadDB()
	if err := rdb.QueryRow(`
		SELECT
			COUNT(*),
			COALESCE(SUM(CASE WHEN created_at >= ? THEN 1 ELSE 0 END), 0),
			COUNT(DISTINCT fingerprint),
			COALESCE(SUM(CASE WHEN is_native = 1 THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN symbolicated = 1 THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(size_bytes), 0)
		FROM crash_events`, cutoff24h,
	).Scan(
		&stats.TotalEvents, &stats.Events24h, &stats.TotalIssues,
		&stats.NativeEvents, &stats.SymbolicatedEvents, &stats.TotalBytes,
	); err != nil {
		return stats, fmt.Errorf("query crash stats: %w", err)
	}
	_ = rdb.QueryRow(`SELECT COUNT(*) FROM crash_symbols`).Scan(&stats.TotalSymbols)
	return stats, nil
}

func (s *Service) buildWhereClauses(f ListFilter) (string, []any, error) {
	var clauses []string
	var args []any

	if plat := strings.ToLower(strings.TrimSpace(f.Platform)); plat != "" {
		clauses = append(clauses, `platform = ?`)
		args = append(args, plat)
	}
	if f.IsTV != nil {
		if *f.IsTV {
			clauses = append(clauses, `is_tv = 1`)
		} else {
			clauses = append(clauses, `is_tv = 0`)
		}
	}
	if f.IsNative != nil {
		if *f.IsNative {
			clauses = append(clauses, `is_native = 1`)
		} else {
			clauses = append(clauses, `is_native = 0`)
		}
	}
	if rel := strings.TrimSpace(f.Release); rel != "" {
		clauses = append(clauses, `release = ?`)
		args = append(args, rel)
	}
	if lvl := strings.ToLower(strings.TrimSpace(f.Level)); lvl != "" {
		clauses = append(clauses, `level = ?`)
		args = append(args, lvl)
	}
	if fp := strings.TrimSpace(f.Fingerprint); fp != "" {
		clauses = append(clauses, `fingerprint = ?`)
		args = append(args, fp)
	}

	loc := buildDateLocation(f.TZOffsetMin)
	if df := strings.TrimSpace(f.DateFrom); df != "" {
		t, err := time.ParseInLocation("2006-01-02", df, loc)
		if err != nil {
			return "", nil, fmt.Errorf("%w: invalid date_from %q (expected YYYY-MM-DD)", db.ErrInvalidInput, df)
		}
		clauses = append(clauses, `created_at >= ?`)
		args = append(args, t.UnixMilli())
	}
	if dt := strings.TrimSpace(f.DateTo); dt != "" {
		t, err := time.ParseInLocation("2006-01-02", dt, loc)
		if err != nil {
			return "", nil, fmt.Errorf("%w: invalid date_to %q (expected YYYY-MM-DD)", db.ErrInvalidInput, dt)
		}
		clauses = append(clauses, `created_at < ?`)
		args = append(args, t.AddDate(0, 0, 1).UnixMilli())
	}
	if kw := strings.TrimSpace(f.Keyword); kw != "" {
		like := "%" + strings.ToLower(kw) + "%"
		clauses = append(clauses, `(LOWER(id) LIKE ? OR LOWER(event_id) LIKE ? OR LOWER(fingerprint) LIKE ? OR LOWER(title) LIKE ? OR LOWER(subtitle) LIKE ? OR LOWER(culprit) LIKE ? OR LOWER(device_name) LIKE ? OR LOWER(release) LIKE ?)`)
		args = append(args, like, like, like, like, like, like, like, like)
	}

	if len(clauses) == 0 {
		return "", args, nil
	}
	return "WHERE " + strings.Join(clauses, " AND "), args, nil
}

// ListIssues returns crash events aggregated by fingerprint.
func (s *Service) ListIssues(f ListFilter) (*IssueListResult, error) {
	if s == nil || s.store == nil {
		return nil, fmt.Errorf("crash service unavailable")
	}
	limit, offset := clampPagination(f.Limit, f.Offset)
	whereSQL, args, err := s.buildWhereClauses(f)
	if err != nil {
		return nil, err
	}

	rdb := s.store.ReadDB()
	var total int
	countSQL := `SELECT COUNT(*) FROM (SELECT 1 FROM crash_events ` + whereSQL + ` GROUP BY fingerprint)`
	if err := rdb.QueryRow(countSQL, args...).Scan(&total); err != nil {
		return nil, fmt.Errorf("count crash issues: %w", err)
	}

	querySQL := `
		WITH filtered AS (
			SELECT *,
			       ROW_NUMBER() OVER (PARTITION BY fingerprint ORDER BY occurred_at DESC, created_at DESC) AS rn
			FROM crash_events ` + whereSQL + `
		),
		agg AS (
			SELECT
				fingerprint,
				COUNT(*) AS event_count,
				COUNT(DISTINCT CASE WHEN device_name != '' THEN device_name ELSE client_ip END) AS device_count,
				MIN(occurred_at) AS first_seen_at,
				MAX(occurred_at) AS last_seen_at,
				MAX(symbolicated) AS any_symbolicated
			FROM filtered
			GROUP BY fingerprint
		)
		SELECT
			agg.fingerprint,
			f.title, f.subtitle, f.culprit, f.level, f.platform,
			f.is_native, f.handled, agg.any_symbolicated,
			agg.event_count, agg.device_count, agg.first_seen_at, agg.last_seen_at,
			f.id, f.release, f.device_name
		FROM agg
		JOIN filtered f ON f.fingerprint = agg.fingerprint AND f.rn = 1
		ORDER BY agg.last_seen_at DESC
		LIMIT ? OFFSET ?`

	queryArgs := append(append([]any{}, args...), limit, offset)
	rows, err := rdb.Query(querySQL, queryArgs...)
	if err != nil {
		return nil, fmt.Errorf("query crash issues: %w", err)
	}
	defer rows.Close()

	items := make([]IssueGroup, 0)
	for rows.Next() {
		var g IssueGroup
		var isNativeInt, handledInt, symInt int
		if err := rows.Scan(
			&g.Fingerprint,
			&g.Title, &g.Subtitle, &g.Culprit, &g.Level, &g.Platform,
			&isNativeInt, &handledInt, &symInt,
			&g.EventCount, &g.DeviceCount, &g.FirstSeenAt, &g.LastSeenAt,
			&g.LatestEventID, &g.LatestRelease, &g.LatestDevice,
		); err != nil {
			return nil, fmt.Errorf("scan crash issue: %w", err)
		}
		g.IsNative = isNativeInt != 0
		g.Handled = handledInt != 0
		g.Symbolicated = symInt != 0
		items = append(items, g)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate crash issues: %w", err)
	}

	platforms, releases, err := s.queryFacets()
	if err != nil {
		return nil, err
	}

	return &IssueListResult{
		Items:     items,
		Total:     total,
		Platforms: platforms,
		Releases:  releases,
	}, nil
}

// ListEvents returns chronological crash event summaries matching filter.
func (s *Service) ListEvents(f ListFilter) (*EventListResult, error) {
	if s == nil || s.store == nil {
		return nil, fmt.Errorf("crash service unavailable")
	}
	limit, offset := clampPagination(f.Limit, f.Offset)
	whereSQL, args, err := s.buildWhereClauses(f)
	if err != nil {
		return nil, err
	}

	rdb := s.store.ReadDB()
	var total int
	var totalBytes int64
	if err := rdb.QueryRow(`SELECT COUNT(*), COALESCE(SUM(size_bytes), 0) FROM crash_events `+whereSQL, args...).Scan(&total, &totalBytes); err != nil {
		return nil, fmt.Errorf("count crash events: %w", err)
	}

	querySQL := `
		SELECT
			id, event_id, fingerprint, level, sdk_platform, platform,
			is_tv, is_native, handled, release, dist, environment,
			app_version, os_version, device_name, title, subtitle, culprit,
			client_ip, symbolicated, symbol_debug_ids, size_bytes,
			occurred_at, created_date, created_at
		FROM crash_events ` + whereSQL + `
		ORDER BY created_at DESC LIMIT ? OFFSET ?`
	queryArgs := append(append([]any{}, args...), limit, offset)
	rows, err := rdb.Query(querySQL, queryArgs...)
	if err != nil {
		return nil, fmt.Errorf("query crash events: %w", err)
	}
	defer rows.Close()

	items := make([]EventSummary, 0)
	for rows.Next() {
		var rec EventSummary
		var isTVInt, isNativeInt, handledInt, symInt int
		if err := rows.Scan(
			&rec.ID, &rec.EventID, &rec.Fingerprint, &rec.Level, &rec.SDKPlatform, &rec.Platform,
			&isTVInt, &isNativeInt, &handledInt, &rec.Release, &rec.Dist, &rec.Environment,
			&rec.AppVersion, &rec.OSVersion, &rec.DeviceName, &rec.Title, &rec.Subtitle, &rec.Culprit,
			&rec.ClientIP, &symInt, &rec.SymbolDebugIDs, &rec.SizeBytes,
			&rec.OccurredAt, &rec.CreatedDate, &rec.CreatedAt,
		); err != nil {
			return nil, fmt.Errorf("scan crash event: %w", err)
		}
		rec.IsTV = isTVInt != 0
		rec.IsNative = isNativeInt != 0
		rec.Handled = handledInt != 0
		rec.Symbolicated = symInt != 0
		items = append(items, rec)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate crash events: %w", err)
	}

	platforms, releases, err := s.queryFacets()
	if err != nil {
		return nil, err
	}

	return &EventListResult{
		Items:          items,
		Total:          total,
		TotalSizeBytes: totalBytes,
		Platforms:      platforms,
		Releases:       releases,
	}, nil
}

// GetEvent fetches a crash event and its parsed details by short id or 32-hex event_id.
func (s *Service) GetEvent(id string) (*EventDetail, error) {
	if s == nil || s.store == nil {
		return nil, fmt.Errorf("crash service unavailable")
	}
	trimmed := strings.TrimSpace(id)
	if trimmed == "" {
		return nil, fmt.Errorf("%w: crash id is required", db.ErrInvalidInput)
	}

	var rec EventDetail
	var parsedJSON string
	var isTVInt, isNativeInt, handledInt, symInt int
	err := s.store.ReadDB().QueryRow(`
		SELECT
			id, event_id, fingerprint, level, sdk_platform, platform,
			is_tv, is_native, handled, release, dist, environment,
			app_version, os_version, device_name, title, subtitle, culprit,
			client_ip, symbolicated, symbol_debug_ids, size_bytes,
			raw_event_json, parsed_json, occurred_at, created_date, created_at
		FROM crash_events
		WHERE LOWER(id) = LOWER(?) OR LOWER(event_id) = LOWER(?)
		LIMIT 1`, trimmed, trimmed,
	).Scan(
		&rec.ID, &rec.EventID, &rec.Fingerprint, &rec.Level, &rec.SDKPlatform, &rec.Platform,
		&isTVInt, &isNativeInt, &handledInt, &rec.Release, &rec.Dist, &rec.Environment,
		&rec.AppVersion, &rec.OSVersion, &rec.DeviceName, &rec.Title, &rec.Subtitle, &rec.Culprit,
		&rec.ClientIP, &symInt, &rec.SymbolDebugIDs, &rec.SizeBytes,
		&rec.RawEvent, &parsedJSON, &rec.OccurredAt, &rec.CreatedDate, &rec.CreatedAt,
	)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, fmt.Errorf("%w: crash event %s", db.ErrNotFound, trimmed)
	}
	if err != nil {
		return nil, fmt.Errorf("get crash event: %w", err)
	}
	rec.IsTV = isTVInt != 0
	rec.IsNative = isNativeInt != 0
	rec.Handled = handledInt != 0
	rec.Symbolicated = symInt != 0
	if err := json.Unmarshal([]byte(parsedJSON), &rec.Parsed); err != nil {
		if reparsed, pErr := ParseEventJSON([]byte(rec.RawEvent), rec.EventID, time.UnixMilli(rec.OccurredAt)); pErr == nil {
			rec.Parsed = *reparsed
		}
	}
	return &rec, nil
}

// ResymbolicateEvent re-parses the raw event JSON and re-runs symbolication using currently uploaded symbols.
func (s *Service) ResymbolicateEvent(id string) (*EventDetail, error) {
	detail, err := s.GetEvent(id)
	if err != nil {
		return nil, err
	}
	symbols, err := s.loadMatchingSymbols(detail.Release, detail.Dist)
	if err != nil {
		return nil, err
	}
	ev, err := ParseEventJSON([]byte(detail.RawEvent), detail.EventID, time.UnixMilli(detail.OccurredAt))
	if err != nil {
		return nil, err
	}
	ev.Attachments = detail.Parsed.Attachments
	SymbolicateEvent(ev, symbols)

	parsedBytes, err := json.Marshal(ev)
	if err != nil {
		return nil, err
	}
	debugIDsCSV := strings.Join(ev.SymbolDebugIDs, ",")
	if _, err := s.store.DB().Exec(`
		UPDATE crash_events
		SET fingerprint = ?, title = ?, subtitle = ?, culprit = ?,
		    symbolicated = ?, symbol_debug_ids = ?, parsed_json = ?
		WHERE id = ?`,
		ev.Fingerprint, ev.Title, ev.Subtitle, ev.Culprit,
		boolToInt(ev.Symbolicated), debugIDsCSV, string(parsedBytes), detail.ID,
	); err != nil {
		return nil, fmt.Errorf("update symbolized crash event: %w", err)
	}
	return s.GetEvent(detail.ID)
}

// DeleteEvent deletes one crash event by id or event_id.
func (s *Service) DeleteEvent(id string) error {
	if s == nil || s.store == nil {
		return fmt.Errorf("crash service unavailable")
	}
	trimmed := strings.TrimSpace(id)
	if trimmed == "" {
		return fmt.Errorf("%w: crash id is required", db.ErrInvalidInput)
	}
	res, err := s.store.DB().Exec(`DELETE FROM crash_events WHERE LOWER(id) = LOWER(?) OR LOWER(event_id) = LOWER(?)`, trimmed, trimmed)
	if err != nil {
		return fmt.Errorf("delete crash event: %w", err)
	}
	n, _ := res.RowsAffected()
	if n == 0 {
		return fmt.Errorf("%w: crash event %s", db.ErrNotFound, trimmed)
	}
	return nil
}

// DeleteIssue deletes all crash events sharing the given fingerprint.
func (s *Service) DeleteIssue(fingerprint string) (int64, error) {
	if s == nil || s.store == nil {
		return 0, fmt.Errorf("crash service unavailable")
	}
	fp := strings.TrimSpace(fingerprint)
	if fp == "" {
		return 0, fmt.Errorf("%w: fingerprint is required", db.ErrInvalidInput)
	}
	res, err := s.store.DB().Exec(`DELETE FROM crash_events WHERE fingerprint = ?`, fp)
	if err != nil {
		return 0, fmt.Errorf("delete crash issue: %w", err)
	}
	n, _ := res.RowsAffected()
	if n == 0 {
		return 0, fmt.Errorf("%w: crash issue %s", db.ErrNotFound, fp)
	}
	return n, nil
}

// Prune removes crash events matching olderThanDays, release, fingerprint, or all=true.
func (s *Service) Prune(olderThanDays int, release, fingerprint string, all bool) (int64, error) {
	if s == nil || s.store == nil {
		return 0, fmt.Errorf("crash service unavailable")
	}
	rel := strings.TrimSpace(release)
	fp := strings.TrimSpace(fingerprint)
	if !all && olderThanDays <= 0 && rel == "" && fp == "" {
		return 0, fmt.Errorf("%w: specify older_than_days, release, fingerprint, or all=true", db.ErrInvalidInput)
	}
	var res sql.Result
	var err error
	if all {
		res, err = s.store.DB().Exec(`DELETE FROM crash_events`)
	} else {
		var clauses []string
		var args []any
		if olderThanDays > 0 {
			cutoffMs := s.nowFn().UnixMilli() - int64(olderThanDays)*24*60*60*1000
			clauses = append(clauses, `created_at < ?`)
			args = append(args, cutoffMs)
		}
		if rel != "" {
			clauses = append(clauses, `release = ?`)
			args = append(args, rel)
		}
		if fp != "" {
			clauses = append(clauses, `fingerprint = ?`)
			args = append(args, fp)
		}
		res, err = s.store.DB().Exec(`DELETE FROM crash_events WHERE `+strings.Join(clauses, " AND "), args...)
	}
	if err != nil {
		return 0, fmt.Errorf("prune crash events: %w", err)
	}
	n, _ := res.RowsAffected()
	return n, nil
}

// EnforceRetention deletes crash events older than RetentionDays or beyond MaxRetainedEvents.
func (s *Service) EnforceRetention() error {
	if s == nil || s.store == nil {
		return nil
	}
	cutoffMs := s.nowFn().UnixMilli() - int64(RetentionDays)*24*60*60*1000
	if _, err := s.store.DB().Exec(`DELETE FROM crash_events WHERE created_at < ?`, cutoffMs); err != nil {
		return err
	}
	if _, err := s.store.DB().Exec(`
		DELETE FROM crash_events
		WHERE id IN (
			SELECT id FROM crash_events ORDER BY created_at DESC LIMIT -1 OFFSET ?
		)`, MaxRetainedEvents); err != nil {
		return err
	}
	return nil
}

// UploadSymbol stores a debug symbol file, extracts its ELF/Mach-O IDs, and re-symbolicates matching recent events.
func (s *Service) UploadSymbol(in SymbolUploadInput) (*SymbolRecord, int, error) {
	if s == nil || s.store == nil {
		return nil, 0, fmt.Errorf("crash service unavailable")
	}
	if len(in.Data) == 0 {
		return nil, 0, fmt.Errorf("%w: symbol file is empty", db.ErrInvalidInput)
	}
	if len(in.Data) > MaxSymbolFileBytes {
		return nil, 0, ErrSymbolTooLarge
	}

	safeName := sanitizeSymbolFilename(in.Filename)
	if safeName == "" {
		return nil, 0, fmt.Errorf("%w: invalid symbol filename", db.ErrInvalidInput)
	}

	symID, err := generateShortID()
	if err != nil {
		return nil, 0, fmt.Errorf("generate symbol id: %w", err)
	}

	symDir := filepath.Join(s.store.DataDir(), "crash_symbols")
	if err := os.MkdirAll(symDir, 0o755); err != nil {
		return nil, 0, fmt.Errorf("create symbol dir: %w", err)
	}
	filePath := filepath.Join(symDir, symID+"_"+safeName)
	if err := os.WriteFile(filePath, in.Data, 0o644); err != nil {
		return nil, 0, fmt.Errorf("write symbol file: %w", err)
	}

	kind, debugID, codeID, detectedArch, inspErr := InspectSymbolFile(filePath, safeName)
	if inspErr != nil {
		_ = os.Remove(filePath)
		return nil, 0, fmt.Errorf("%w: %v", db.ErrInvalidInput, inspErr)
	}

	release := truncateRunes(strings.TrimSpace(in.Release), 160)
	dist := truncateRunes(strings.TrimSpace(in.Dist), 120)
	plat := strings.ToLower(strings.TrimSpace(in.Platform))
	arch := strings.ToLower(strings.TrimSpace(in.Arch))
	if arch == "" {
		arch = detectedArch
	}

	sum := sha256.Sum256(in.Data)
	shaHex := hex.EncodeToString(sum[:])
	nowMs := s.nowFn().UnixMilli()

	// Remove previous symbol file with identical (release, dist, filename) to prevent duplicates
	var oldIDs []string
	var oldPaths []string
	rows, qErr := s.store.DB().Query(`SELECT id, file_path FROM crash_symbols WHERE release = ? AND dist = ? AND filename = ?`, release, dist, safeName)
	if qErr == nil {
		for rows.Next() {
			var oid, opath string
			if rows.Scan(&oid, &opath) == nil {
				oldIDs = append(oldIDs, oid)
				oldPaths = append(oldPaths, opath)
			}
		}
		_ = rows.Close()
	}

	if _, err := s.store.DB().Exec(`
		INSERT INTO crash_symbols (
			id, release, dist, platform, arch, kind, debug_id, code_id,
			filename, file_path, sha256, size_bytes, created_at
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		symID, release, dist, plat, arch, kind, debugID, codeID,
		safeName, filePath, shaHex, int64(len(in.Data)), nowMs,
	); err != nil {
		_ = os.Remove(filePath)
		return nil, 0, fmt.Errorf("insert crash symbol: %w", err)
	}

	for i, oid := range oldIDs {
		_, _ = s.store.DB().Exec(`DELETE FROM crash_symbols WHERE id = ?`, oid)
		if oldPaths[i] != "" && oldPaths[i] != filePath {
			_ = os.Remove(oldPaths[i])
		}
	}

	rec := &SymbolRecord{
		ID:        symID,
		Release:   release,
		Dist:      dist,
		Platform:  plat,
		Arch:      arch,
		Kind:      kind,
		DebugID:   debugID,
		CodeID:    codeID,
		Filename:  safeName,
		FilePath:  filePath,
		SHA256:    shaHex,
		SizeBytes: int64(len(in.Data)),
		CreatedAt: nowMs,
	}

	resymCount := s.resymbolicatePendingEvents(rec)
	return rec, resymCount, nil
}

func (s *Service) resymbolicatePendingEvents(sym *SymbolRecord) int {
	var clauses []string
	var args []any
	clauses = append(clauses, `symbolicated = 0`)
	if sym.Release != "" {
		clauses = append(clauses, `(release = ? OR release = '')`)
		args = append(args, sym.Release)
	}
	if sym.Dist != "" {
		clauses = append(clauses, `(dist = ? OR dist = '')`)
		args = append(args, sym.Dist)
	}
	q := `SELECT id FROM crash_events WHERE ` + strings.Join(clauses, " AND ") + ` ORDER BY created_at DESC LIMIT ?`
	args = append(args, maxAutoResymbolicatePerBatch)
	rows, err := s.store.ReadDB().Query(q, args...)
	if err != nil {
		return 0
	}
	var ids []string
	for rows.Next() {
		var id string
		if rows.Scan(&id) == nil {
			ids = append(ids, id)
		}
	}
	_ = rows.Close()

	updated := 0
	for _, id := range ids {
		det, err := s.ResymbolicateEvent(id)
		if err == nil && det != nil && det.Symbolicated {
			updated++
		}
	}
	return updated
}

// ListSymbols lists uploaded symbol files, optionally filtered by release.
func (s *Service) ListSymbols(release string) ([]SymbolRecord, error) {
	if s == nil || s.store == nil {
		return nil, fmt.Errorf("crash service unavailable")
	}
	var rows *sql.Rows
	var err error
	rel := strings.TrimSpace(release)
	if rel != "" {
		rows, err = s.store.ReadDB().Query(`
			SELECT id, release, dist, platform, arch, kind, debug_id, code_id, filename, file_path, sha256, size_bytes, created_at
			FROM crash_symbols WHERE release = ? ORDER BY created_at DESC`, rel)
	} else {
		rows, err = s.store.ReadDB().Query(`
			SELECT id, release, dist, platform, arch, kind, debug_id, code_id, filename, file_path, sha256, size_bytes, created_at
			FROM crash_symbols ORDER BY created_at DESC`)
	}
	if err != nil {
		return nil, fmt.Errorf("list crash symbols: %w", err)
	}
	defer rows.Close()

	out := make([]SymbolRecord, 0)
	for rows.Next() {
		var rec SymbolRecord
		if err := rows.Scan(
			&rec.ID, &rec.Release, &rec.Dist, &rec.Platform, &rec.Arch, &rec.Kind,
			&rec.DebugID, &rec.CodeID, &rec.Filename, &rec.FilePath, &rec.SHA256, &rec.SizeBytes, &rec.CreatedAt,
		); err != nil {
			return nil, fmt.Errorf("scan crash symbol: %w", err)
		}
		out = append(out, rec)
	}
	return out, rows.Err()
}

// DeleteSymbol removes a symbol metadata row and its disk file.
func (s *Service) DeleteSymbol(id string) error {
	if s == nil || s.store == nil {
		return fmt.Errorf("crash service unavailable")
	}
	trimmed := strings.TrimSpace(id)
	if trimmed == "" {
		return fmt.Errorf("%w: symbol id is required", db.ErrInvalidInput)
	}
	var filePath string
	err := s.store.ReadDB().QueryRow(`SELECT file_path FROM crash_symbols WHERE LOWER(id) = LOWER(?)`, trimmed).Scan(&filePath)
	if errors.Is(err, sql.ErrNoRows) {
		return fmt.Errorf("%w: crash symbol %s", db.ErrNotFound, trimmed)
	}
	if err != nil {
		return err
	}
	if _, err := s.store.DB().Exec(`DELETE FROM crash_symbols WHERE LOWER(id) = LOWER(?)`, trimmed); err != nil {
		return err
	}
	if filePath != "" {
		_ = os.Remove(filePath)
	}
	return nil
}

func (s *Service) loadMatchingSymbols(release, dist string) ([]SymbolRecord, error) {
	rows, err := s.store.ReadDB().Query(`
		SELECT id, release, dist, platform, arch, kind, debug_id, code_id, filename, file_path, sha256, size_bytes, created_at
		FROM crash_symbols
		WHERE (release = ? OR release = '') AND (dist = ? OR dist = '')
		ORDER BY created_at DESC`, strings.TrimSpace(release), strings.TrimSpace(dist))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]SymbolRecord, 0)
	for rows.Next() {
		var rec SymbolRecord
		if err := rows.Scan(
			&rec.ID, &rec.Release, &rec.Dist, &rec.Platform, &rec.Arch, &rec.Kind,
			&rec.DebugID, &rec.CodeID, &rec.Filename, &rec.FilePath, &rec.SHA256, &rec.SizeBytes, &rec.CreatedAt,
		); err != nil {
			return nil, err
		}
		out = append(out, rec)
	}
	return out, rows.Err()
}

func (s *Service) queryFacets() (platforms, releases []string, err error) {
	platforms, err = s.queryDistinctStrings(`SELECT DISTINCT platform FROM crash_events WHERE platform != '' ORDER BY platform ASC`)
	if err != nil {
		return nil, nil, err
	}
	releases, err = s.queryDistinctStrings(`SELECT DISTINCT release FROM crash_events WHERE release != '' ORDER BY release DESC`)
	if err != nil {
		return nil, nil, err
	}
	return platforms, releases, nil
}

func (s *Service) queryDistinctStrings(query string) ([]string, error) {
	rows, err := s.store.ReadDB().Query(query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]string, 0)
	for rows.Next() {
		var v string
		if err := rows.Scan(&v); err != nil {
			return nil, err
		}
		out = append(out, v)
	}
	return out, rows.Err()
}

func sanitizeSymbolFilename(raw string) string {
	base := filepath.Base(strings.TrimSpace(strings.ReplaceAll(raw, "\\", "/")))
	if base == "" || base == "." || base == ".." {
		return ""
	}
	cleaned := safeFilenameRe.ReplaceAllString(base, "_")
	cleaned = strings.Trim(cleaned, "._")
	if cleaned == "" {
		return ""
	}
	return truncateRunes(cleaned, 120)
}

func clampPagination(limit, offset int) (int, int) {
	if limit <= 0 {
		limit = 25
	}
	if limit > 200 {
		limit = 200
	}
	if offset < 0 {
		offset = 0
	}
	return limit, offset
}

func buildDateLocation(tzOffsetMin *int) *time.Location {
	if tzOffsetMin == nil {
		return time.Local
	}
	offsetMin := *tzOffsetMin
	if offsetMin < -14*60 || offsetMin > 14*60 {
		return time.Local
	}
	return time.FixedZone("client", -offsetMin*60)
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}
