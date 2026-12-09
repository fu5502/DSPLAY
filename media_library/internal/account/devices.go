package account

import (
	"database/sql"
	"errors"
	"strings"
	"io.github.fu5502/media_library/internal/security"
)

type DeviceView struct {
	ID                    string `json:"id"`
	AccountID             string `json:"account_id"`
	DeviceClass           string `json:"device_class"`
	Platform              string `json:"platform"`
	Name                  string `json:"name"`
	AppVersion            string `json:"app_version"`
	LastSeenAt            *int64 `json:"last_seen_at,omitempty"`
	CreatedAt             int64  `json:"created_at"`
	IsCurrentDevice       bool   `json:"is_current_device"`
	LastSyncAt            *int64 `json:"last_sync_at,omitempty"`
	LastLibraryPullAt     *int64 `json:"last_library_pull_at,omitempty"`
	LastLibraryPushAt     *int64 `json:"last_library_push_at,omitempty"`
	LastLibraryRevision   int64  `json:"last_library_revision"`
	LibraryHeadRevision   int64  `json:"library_head_revision"`
	PendingLibraryRecords int64  `json:"pending_library_records"`
	LastStateSyncAt       *int64 `json:"last_state_sync_at,omitempty"`
	LastChangeSeq         int64  `json:"last_change_seq"`
	LatestChangeSeq       int64  `json:"latest_change_seq"`
	PendingStateChanges   int64  `json:"pending_state_changes"`
	WrittenRecordsCount   int64  `json:"written_records_count"`
	WrittenMediaCount     int64  `json:"written_media_count"`
	SyncStatus            string `json:"sync_status"`
	ActiveSessions        int    `json:"active_sessions"`
	LastIP                string `json:"last_ip,omitempty"`
}

type SessionView struct {
	TokenID   string `json:"token_id"`
	AccountID string `json:"account_id"`

	DeviceID    string `json:"device_id"`
	DeviceName  string `json:"device_name,omitempty"`
	DeviceClass string `json:"device_class,omitempty"`

	IP               string `json:"ip,omitempty"`
	CreatedAt        int64  `json:"created_at"`
	LastUsedAt       int64  `json:"last_used_at"`
	ExpiresAt        int64  `json:"expires_at"`
	IsCurrentSession bool   `json:"is_current_session"`
}

func nullablePositiveInt64(v sql.NullInt64) *int64 {
	if !v.Valid || v.Int64 <= 0 {
		return nil
	}
	n := v.Int64
	return &n
}

func (s *Service) ListDevices(p *Principal) ([]DeviceView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	rdb := s.store.ReadDB()
	nowMs := s.nowFn().UnixMilli()

	var headRev, latestChangeSeq int64
	_ = rdb.QueryRow(`SELECT COALESCE(MAX(revision), 0) FROM account_library_records WHERE account_id = ?`, p.AccountID).Scan(&headRev)
	_ = rdb.QueryRow(`SELECT next_change_seq FROM accounts WHERE id = ?`, p.AccountID).Scan(&latestChangeSeq)

	type sessionStat struct {
		active int
		lastIP string
	}
	sessionStats := make(map[string]sessionStat)
	if sRows, err := rdb.Query(`
		SELECT device_id, ip, expires_at
		FROM sessions
		WHERE account_id = ?
		ORDER BY last_used_at DESC`,
		p.AccountID,
	); err == nil {
		defer sRows.Close()
		for sRows.Next() {
			var devID, ip string
			var expiresAt int64
			if scanErr := sRows.Scan(&devID, &ip, &expiresAt); scanErr != nil {
				break
			}
			st := sessionStats[devID]
			if st.lastIP == "" && strings.TrimSpace(ip) != "" {
				st.lastIP = strings.TrimSpace(ip)
			}
			if expiresAt > nowMs {
				st.active++
			}
			sessionStats[devID] = st
		}
	}

	type writtenStat struct {
		total int64
		media int64
	}
	writtenStats := make(map[string]writtenStat)
	if wRows, err := rdb.Query(`
		SELECT updated_by_device_id,
		       COUNT(*),
		       SUM(CASE WHEN kind = 'media' THEN 1 ELSE 0 END)
		FROM account_library_records
		WHERE account_id = ? AND deleted = 0 AND updated_by_device_id != ''
		GROUP BY updated_by_device_id`,
		p.AccountID,
	); err == nil {
		defer wRows.Close()
		for wRows.Next() {
			var devID string
			var total, media int64
			if scanErr := wRows.Scan(&devID, &total, &media); scanErr != nil {
				break
			}
			writtenStats[devID] = writtenStat{total: total, media: media}
		}
	}

	query := `
		SELECT id, account_id, device_class, platform, name, app_version,
		       last_seen_at, created_at,
		       last_sync_at, last_library_pull_at, last_library_push_at, last_library_revision,
		       last_state_sync_at, last_change_seq
		FROM devices
		WHERE account_id = ?
		ORDER BY CASE WHEN device_class = 'web' THEN 1 ELSE 0 END ASC,
		         COALESCE(last_sync_at, last_seen_at, created_at) DESC`

	rows, err := rdb.Query(query, p.AccountID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	pendingCache := make(map[int64]int64)
	out := make([]DeviceView, 0)
	for rows.Next() {
		var (
			d                                          DeviceView
			lastSeen, lastSync, libPull, libPush, stAt sql.NullInt64
		)
		if err := rows.Scan(
			&d.ID, &d.AccountID, &d.DeviceClass, &d.Platform, &d.Name, &d.AppVersion,
			&lastSeen, &d.CreatedAt,
			&lastSync, &libPull, &libPush, &d.LastLibraryRevision,
			&stAt, &d.LastChangeSeq,
		); err != nil {
			return nil, err
		}
		d.LastSeenAt = nullablePositiveInt64(lastSeen)
		d.LastSyncAt = nullablePositiveInt64(lastSync)
		d.LastLibraryPullAt = nullablePositiveInt64(libPull)
		d.LastLibraryPushAt = nullablePositiveInt64(libPush)
		d.LastStateSyncAt = nullablePositiveInt64(stAt)
		d.IsCurrentDevice = d.ID == p.DeviceID
		d.LibraryHeadRevision = headRev
		d.LatestChangeSeq = latestChangeSeq

		if st, ok := sessionStats[d.ID]; ok {
			d.ActiveSessions = st.active
			d.LastIP = st.lastIP
		}
		if ws, ok := writtenStats[d.ID]; ok {
			d.WrittenRecordsCount = ws.total
			d.WrittenMediaCount = ws.media
		}

		if d.DeviceClass == "web" {
			d.SyncStatus = "web"
			d.PendingLibraryRecords = 0
			d.PendingStateChanges = 0
		} else {
			if headRev > d.LastLibraryRevision {
				if cached, ok := pendingCache[d.LastLibraryRevision]; ok {
					d.PendingLibraryRecords = cached
				} else {
					var pending int64
					_ = rdb.QueryRow(
						`SELECT COUNT(*) FROM account_library_records WHERE account_id = ? AND revision > ?`,
						p.AccountID, d.LastLibraryRevision,
					).Scan(&pending)
					pendingCache[d.LastLibraryRevision] = pending
					d.PendingLibraryRecords = pending
				}
			}
			if latestChangeSeq > d.LastChangeSeq {
				d.PendingStateChanges = latestChangeSeq - d.LastChangeSeq
			}
			switch {
			case d.LastSyncAt == nil:
				d.SyncStatus = "never"
			case d.PendingLibraryRecords > 0 || d.PendingStateChanges > 0:
				d.SyncStatus = "behind"
			default:
				d.SyncStatus = "synced"
			}
		}
		out = append(out, d)
	}
	return out, rows.Err()
}

func (s *Service) RevokeDevice(p *Principal, deviceID, ip string) error {
	if p == nil {
		return ErrUnauthorized
	}
	targetID := strings.TrimSpace(deviceID)
	if targetID == "" {
		return ErrNotFound
	}
	var exists int
	if err := s.store.ReadDB().QueryRow(`SELECT COUNT(*) FROM devices WHERE id = ? AND account_id = ?`, targetID, p.AccountID).Scan(&exists); err != nil {
		return err
	}
	if exists == 0 {
		return ErrNotFound
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`DELETE FROM sessions WHERE account_id = ? AND device_id = ?`, p.AccountID, targetID); err != nil {
		return err
	}
	if _, err := tx.Exec(`DELETE FROM devices WHERE id = ? AND account_id = ?`, targetID, p.AccountID); err != nil {
		return err
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    p.AccountID,
		AccountID:  p.AccountID,
		Action:     "device.revoked",
		TargetType: "device",
		TargetID:   targetID,
		IP:         strings.TrimSpace(ip),
	}); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Service) ListSessions(p *Principal) ([]SessionView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	query := `
		SELECT s.token_id, s.account_id, s.device_id, d.name, d.device_class,
		       s.ip, s.created_at, s.last_used_at, s.expires_at
		FROM sessions s
		LEFT JOIN devices d ON d.id = s.device_id AND d.account_id = s.account_id
		WHERE s.account_id = ?`
	args := []any{p.AccountID}
	query += ` ORDER BY s.last_used_at DESC`

	rows, err := s.store.ReadDB().Query(query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]SessionView, 0)
	for rows.Next() {
		var (
			sv            SessionView
			devName, devC sql.NullString
		)
		if err := rows.Scan(
			&sv.TokenID, &sv.AccountID, &sv.DeviceID, &devName, &devC,
			&sv.IP, &sv.CreatedAt, &sv.LastUsedAt, &sv.ExpiresAt,
		); err != nil {
			return nil, err
		}

		sv.DeviceName = devName.String
		sv.DeviceClass = devC.String
		sv.IsCurrentSession = sv.TokenID == p.TokenID
		out = append(out, sv)
	}
	return out, rows.Err()
}

func (s *Service) RevokeSession(p *Principal, tokenID, ip string) error {
	if p == nil {
		return ErrUnauthorized
	}
	targetTok := strings.TrimSpace(tokenID)
	if targetTok == "" {
		return ErrNotFound
	}
	var targetAccountID string
	err := s.store.ReadDB().QueryRow(`
		SELECT account_id FROM sessions WHERE token_id = ? AND account_id = ?`,
		targetTok, p.AccountID,
	).Scan(&targetAccountID)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrNotFound
	}
	if err != nil {
		return err
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`DELETE FROM sessions WHERE token_id = ? AND account_id = ?`, targetTok, p.AccountID); err != nil {
		return err
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    p.AccountID,
		AccountID:  p.AccountID,
		Action:     "session.revoked",
		TargetType: "session",
		TargetID:   targetTok,
		IP:         strings.TrimSpace(ip),
	}); err != nil {
		return err
	}
	return tx.Commit()
}
