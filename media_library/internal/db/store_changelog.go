package db

import (
	"database/sql"
	"fmt"
	"strings"
)

// AppendAccountChangeTx allocates the next account-monotonic change_log sequence number
// inside tx and inserts an incremental sync record for downstream clients.
func AppendAccountChangeTx(tx *sql.Tx, accountID string, entity, entityID, op string, nowMs int64) (int64, error) {
	return AppendAccountChangeWithDeviceTx(tx, accountID, "", entity, entityID, op, nowMs)
}

// AppendAccountChangeWithDeviceTx allocates the next account-monotonic change_log
// sequence number inside tx and records the originating device_id when available.
func AppendAccountChangeWithDeviceTx(tx *sql.Tx, accountID, deviceID, entity, entityID, op string, nowMs int64) (int64, error) {
	scopeAccountID := strings.TrimSpace(accountID)
	devID := strings.TrimSpace(deviceID)
	ent := strings.TrimSpace(entity)
	eid := strings.TrimSpace(entityID)
	act := strings.TrimSpace(op)
	if tx == nil || scopeAccountID == "" || ent == "" || eid == "" || act == "" {
		return 0, fmt.Errorf("%w: invalid change_log arguments", ErrInvalidInput)
	}

	res, err := tx.Exec(`UPDATE accounts SET next_change_seq = next_change_seq + 1 WHERE id = ?`, scopeAccountID)
	if err != nil {
		return 0, err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return 0, ErrNotFound
	}

	var seq int64
	if err := tx.QueryRow(`SELECT next_change_seq FROM accounts WHERE id = ?`, scopeAccountID).Scan(&seq); err != nil {
		return 0, err
	}

	if _, err := tx.Exec(`
		INSERT INTO change_log(account_id, seq, entity, entity_id, op, created_at, device_id)
		VALUES (?, ?, ?, ?, ?, ?, ?)`,
		scopeAccountID, seq, ent, eid, act, nowMs, devID,
	); err != nil {
		return 0, err
	}
	return seq, nil
}
