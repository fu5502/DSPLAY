package account

import (
	"database/sql"
	"errors"
	"strings"
	"ttplay/media_library/internal/security"
)

type DeviceView struct {
	ID              string `json:"id"`
	AccountID       string `json:"account_id"`
	DeviceClass     string `json:"device_class"`
	Platform        string `json:"platform"`
	Name            string `json:"name"`
	AppVersion      string `json:"app_version"`
	LastSeenAt      *int64 `json:"last_seen_at,omitempty"`
	CreatedAt       int64  `json:"created_at"`
	IsCurrentDevice bool   `json:"is_current_device"`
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

func (s *Service) ListDevices(p *Principal) ([]DeviceView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	query := `
		SELECT id, account_id, device_class, platform, name, app_version, last_seen_at, created_at
		FROM devices
		WHERE account_id = ?`
	args := []any{p.AccountID}
	query += ` ORDER BY COALESCE(last_seen_at, created_at) DESC`

	rows, err := s.store.ReadDB().Query(query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]DeviceView, 0)
	for rows.Next() {
		var (
			d    DeviceView
			last sql.NullInt64
		)
		if err := rows.Scan(&d.ID, &d.AccountID, &d.DeviceClass, &d.Platform, &d.Name, &d.AppVersion, &last, &d.CreatedAt); err != nil {
			return nil, err
		}
		if last.Valid {
			v := last.Int64
			d.LastSeenAt = &v
		}
		d.IsCurrentDevice = d.ID == p.DeviceID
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
