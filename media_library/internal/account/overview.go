package account

import (
	"database/sql"
	"sort"
	"strings"
)

type OverviewAccountInfo struct {
	AccountID      string `json:"account_id"`
	Username       string `json:"username"`
	Nickname       string `json:"nickname"`
	Email          string `json:"email,omitempty"`
	Status         string `json:"status"`
	CreatedAt      int64  `json:"created_at"`
	LastActiveAt   *int64 `json:"last_active_at,omitempty"`
	E2EEEnabled    bool   `json:"e2ee_enabled"`
	KeyWrapsCount  int    `json:"key_wraps_count"`
	HasRecoveryKey bool   `json:"has_recovery_key"`
}

type OverviewLibraryStats struct {
	MediaCount              int64            `json:"media_count"`
	FileCount               int64            `json:"file_count"`
	MountCount              int64            `json:"mount_count"`
	RangeCount              int64            `json:"range_count"`
	FolderCount             int64            `json:"folder_count"`
	CredentialCount         int64            `json:"credential_count"`
	IptvCount               int64            `json:"iptv_count"`
	ConnectionCount         int64            `json:"connection_count"`
	ActiveRecordsTotal      int64            `json:"active_records_total"`
	TombstoneRecordsTotal   int64            `json:"tombstone_records_total"`
	StorageBytes            int64            `json:"storage_bytes"`
	StorageBytesByKind      map[string]int64 `json:"storage_bytes_by_kind"`
	HeadRevision            int64            `json:"head_revision"`
	LastUpdatedAt           *int64           `json:"last_updated_at,omitempty"`
	LastUpdatedByDeviceID   string           `json:"last_updated_by_device_id,omitempty"`
	LastUpdatedByDeviceName string           `json:"last_updated_by_device_name,omitempty"`
	QuotaMaxSources         int              `json:"quota_max_sources"`
	QuotaMaxFiles           int              `json:"quota_max_files"`
}

type OverviewPersonalStateStats struct {
	WatchProgressTotal int64            `json:"watch_progress_total"`
	WatchedCount       int64            `json:"watched_count"`
	InProgressCount    int64            `json:"in_progress_count"`
	LastPlayedAt       *int64           `json:"last_played_at,omitempty"`
	ProgressUpdatedAt  *int64           `json:"progress_updated_at,omitempty"`
	FavoritesCount     int64            `json:"favorites_count"`
	FavoritesUpdatedAt *int64           `json:"favorites_updated_at,omitempty"`
	ListsTotal         int64            `json:"lists_total"`
	ListsByKind        map[string]int64 `json:"lists_by_kind"`
	ListEntriesCount   int64            `json:"list_entries_count"`
	ListsUpdatedAt     *int64           `json:"lists_updated_at,omitempty"`
	KVCount            int64            `json:"kv_count"`
	KVBytes            int64            `json:"kv_bytes"`
	KVNamespaces       map[string]int64 `json:"kv_namespaces"`
	KVUpdatedAt        *int64           `json:"kv_updated_at,omitempty"`
	LatestChangeSeq    int64            `json:"latest_change_seq"`
	LastStateUpdatedAt *int64           `json:"last_state_updated_at,omitempty"`
}

type OverviewSyncSummary struct {
	LastSyncAt              *int64 `json:"last_sync_at,omitempty"`
	LastLibrarySyncAt       *int64 `json:"last_library_sync_at,omitempty"`
	LastStateSyncAt         *int64 `json:"last_state_sync_at,omitempty"`
	TotalStorageBytes       int64  `json:"total_storage_bytes"`
	DevicesTotal            int    `json:"devices_total"`
	DevicesClientTotal      int    `json:"devices_client_total"`
	DevicesSyncedCount      int    `json:"devices_synced_count"`
	DevicesBehindCount      int    `json:"devices_behind_count"`
	DevicesNeverSyncedCount int    `json:"devices_never_synced_count"`
	ActiveSessionsCount     int    `json:"active_sessions_count"`
}

type OverviewActivityItem struct {
	Category    string `json:"category"` // library | state
	Kind        string `json:"kind"`     // media, mount, range, folder, credential, iptv, connection, progress, favorite, list, kv
	Op          string `json:"op"`       // upsert | delete
	Count       int64  `json:"count"`
	SourceCount int64  `json:"source_count,omitempty"`
	Bytes       int64  `json:"bytes,omitempty"`
	MaxRevision int64  `json:"max_revision,omitempty"`
	MaxSeq      int64  `json:"max_seq,omitempty"`
	DeviceID    string `json:"device_id,omitempty"`
	DeviceName  string `json:"device_name,omitempty"`
	Timestamp   int64  `json:"timestamp"`
}

type AccountOverview struct {
	Account        OverviewAccountInfo        `json:"account"`
	Library        OverviewLibraryStats       `json:"library"`
	PersonalState  OverviewPersonalStateStats `json:"personal_state"`
	Sync           OverviewSyncSummary        `json:"sync"`
	Devices        []DeviceView               `json:"devices"`
	RecentActivity []OverviewActivityItem     `json:"recent_activity"`
}

func maxOptInt64(vals ...*int64) *int64 {
	var best int64
	for _, v := range vals {
		if v != nil && *v > best {
			best = *v
		}
	}
	if best <= 0 {
		return nil
	}
	return &best
}

func (s *Service) GetAccountOverview(p *Principal) (*AccountOverview, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	rdb := s.store.ReadDB()

	ov := &AccountOverview{
		Account: OverviewAccountInfo{
			AccountID: p.AccountID,
		},
		Library: OverviewLibraryStats{
			StorageBytesByKind: make(map[string]int64),
		},
		PersonalState: OverviewPersonalStateStats{
			ListsByKind:  make(map[string]int64),
			KVNamespaces: make(map[string]int64),
		},
		Devices:        make([]DeviceView, 0),
		RecentActivity: make([]OverviewActivityItem, 0),
	}

	var (
		email       sql.NullString
		nickname    sql.NullString
		lastActive  sql.NullInt64
		recoveryHsh string
	)
	if err := rdb.QueryRow(`
		SELECT username, COALESCE(NULLIF(nickname,''), username), email, status,
		       created_at, last_active_at, recovery_hash, next_change_seq,
		       quota_max_sources, quota_max_files
		FROM accounts
		WHERE id = ?`,
		p.AccountID,
	).Scan(
		&ov.Account.Username, &nickname, &email, &ov.Account.Status,
		&ov.Account.CreatedAt, &lastActive, &recoveryHsh,
		&ov.PersonalState.LatestChangeSeq,
		&ov.Library.QuotaMaxSources, &ov.Library.QuotaMaxFiles,
	); err != nil {
		if err == sql.ErrNoRows {
			return nil, ErrNotFound
		}
		return nil, err
	}
	ov.Account.Nickname = nickname.String
	ov.Account.Email = email.String
	ov.Account.LastActiveAt = nullablePositiveInt64(lastActive)
	ov.Account.HasRecoveryKey = strings.TrimSpace(recoveryHsh) != ""

	_ = rdb.QueryRow(`SELECT COUNT(*) FROM account_key_wraps WHERE account_id = ?`, p.AccountID).Scan(&ov.Account.KeyWrapsCount)
	ov.Account.E2EEEnabled = ov.Account.KeyWrapsCount > 0

	// Devices (and map of device_id -> name for attributing records & events)
	devices, err := s.ListDevices(p)
	if err != nil {
		return nil, err
	}
	ov.Devices = devices
	deviceNames := make(map[string]string, len(devices))
	var maxDevSync, maxDevLibPull, maxDevLibPush, maxDevState *int64
	for _, d := range devices {
		name := strings.TrimSpace(d.Name)
		if name == "" {
			name = d.ID
		}
		deviceNames[d.ID] = name
		ov.Sync.DevicesTotal++
		ov.Sync.ActiveSessionsCount += d.ActiveSessions
		if d.DeviceClass != "web" {
			ov.Sync.DevicesClientTotal++
			switch d.SyncStatus {
			case "synced":
				ov.Sync.DevicesSyncedCount++
			case "behind":
				ov.Sync.DevicesBehindCount++
			case "never":
				ov.Sync.DevicesNeverSyncedCount++
			}
		}
		maxDevSync = maxOptInt64(maxDevSync, d.LastSyncAt)
		maxDevLibPull = maxOptInt64(maxDevLibPull, d.LastLibraryPullAt)
		maxDevLibPush = maxOptInt64(maxDevLibPush, d.LastLibraryPushAt)
		maxDevState = maxOptInt64(maxDevState, d.LastStateSyncAt)
	}

	// Library records breakdown
	if rows, qErr := rdb.Query(`
		SELECT kind, deleted, COUNT(*), COALESCE(SUM(source_count), 0), COALESCE(SUM(LENGTH(ciphertext)), 0)
		FROM account_library_records
		WHERE account_id = ?
		GROUP BY kind, deleted`,
		p.AccountID,
	); qErr == nil {
		defer rows.Close()
		for rows.Next() {
			var (
				kind       string
				deleted    int
				cnt        int64
				srcCnt     int64
				cipherSize int64
			)
			if scanErr := rows.Scan(&kind, &deleted, &cnt, &srcCnt, &cipherSize); scanErr != nil {
				break
			}
			ov.Library.StorageBytes += cipherSize
			if cipherSize > 0 {
				ov.Library.StorageBytesByKind[kind] += cipherSize
			}
			if deleted != 0 {
				ov.Library.TombstoneRecordsTotal += cnt
				continue
			}
			ov.Library.ActiveRecordsTotal += cnt
			switch kind {
			case "media":
				ov.Library.MediaCount += cnt
				ov.Library.FileCount += srcCnt
			case "mount":
				ov.Library.MountCount += cnt
			case "range":
				ov.Library.RangeCount += cnt
			case "folder":
				ov.Library.FolderCount += cnt
			case "credential":
				ov.Library.CredentialCount += cnt
			case "iptv":
				ov.Library.IptvCount += cnt
			case "connection":
				ov.Library.ConnectionCount += cnt
			}
		}
	}

	var libMaxUpdated sql.NullInt64
	_ = rdb.QueryRow(`
		SELECT COALESCE(MAX(revision), 0), MAX(CASE WHEN updated_at > 0 THEN updated_at ELSE NULL END)
		FROM account_library_records
		WHERE account_id = ?`,
		p.AccountID,
	).Scan(&ov.Library.HeadRevision, &libMaxUpdated)
	ov.Library.LastUpdatedAt = nullablePositiveInt64(libMaxUpdated)

	var lastLibDevID string
	if err := rdb.QueryRow(`
		SELECT updated_by_device_id
		FROM account_library_records
		WHERE account_id = ? AND updated_at > 0
		ORDER BY updated_at DESC, revision DESC
		LIMIT 1`,
		p.AccountID,
	).Scan(&lastLibDevID); err == nil && strings.TrimSpace(lastLibDevID) != "" {
		ov.Library.LastUpdatedByDeviceID = lastLibDevID
		if name, ok := deviceNames[lastLibDevID]; ok {
			ov.Library.LastUpdatedByDeviceName = name
		} else {
			ov.Library.LastUpdatedByDeviceName = lastLibDevID
		}
	}

	// Personal state: watch_progress
	var lastPlayed, progUpd sql.NullInt64
	_ = rdb.QueryRow(`
		SELECT COUNT(*),
		       COALESCE(SUM(CASE WHEN watched = 1 THEN 1 ELSE 0 END), 0),
		       COALESCE(SUM(CASE WHEN watched = 0 AND position_ms > 0 THEN 1 ELSE 0 END), 0),
		       MAX(last_played_at),
		       MAX(updated_at)
		FROM watch_progress
		WHERE account_id = ?`,
		p.AccountID,
	).Scan(
		&ov.PersonalState.WatchProgressTotal,
		&ov.PersonalState.WatchedCount,
		&ov.PersonalState.InProgressCount,
		&lastPlayed,
		&progUpd,
	)
	ov.PersonalState.LastPlayedAt = nullablePositiveInt64(lastPlayed)
	ov.PersonalState.ProgressUpdatedAt = nullablePositiveInt64(progUpd)

	// Personal state: favorites
	var favUpd sql.NullInt64
	_ = rdb.QueryRow(`
		SELECT COUNT(*), MAX(created_at)
		FROM favorites
		WHERE account_id = ?`,
		p.AccountID,
	).Scan(&ov.PersonalState.FavoritesCount, &favUpd)
	ov.PersonalState.FavoritesUpdatedAt = nullablePositiveInt64(favUpd)

	// Personal state: lists & entries
	var listsUpd sql.NullInt64
	if lRows, lErr := rdb.Query(`
		SELECT kind, COUNT(*), MAX(updated_at)
		FROM lists
		WHERE account_id = ?
		GROUP BY kind`,
		p.AccountID,
	); lErr == nil {
		defer lRows.Close()
		var maxListUpd int64
		for lRows.Next() {
			var k string
			var cnt int64
			var upd sql.NullInt64
			if scanErr := lRows.Scan(&k, &cnt, &upd); scanErr != nil {
				break
			}
			ov.PersonalState.ListsTotal += cnt
			ov.PersonalState.ListsByKind[k] = cnt
			if upd.Valid && upd.Int64 > maxListUpd {
				maxListUpd = upd.Int64
			}
		}
		if maxListUpd > 0 {
			listsUpd = sql.NullInt64{Int64: maxListUpd, Valid: true}
		}
	}
	ov.PersonalState.ListsUpdatedAt = nullablePositiveInt64(listsUpd)
	_ = rdb.QueryRow(`
		SELECT COUNT(*)
		FROM list_entries le
		JOIN lists l ON l.id = le.list_id
		WHERE l.account_id = ?`,
		p.AccountID,
	).Scan(&ov.PersonalState.ListEntriesCount)

	// Personal state: sync_kv
	var kvUpd sql.NullInt64
	if kRows, kErr := rdb.Query(`
		SELECT namespace, COUNT(*), COALESCE(SUM(LENGTH(value_json)), 0), MAX(updated_at)
		FROM sync_kv
		WHERE account_id = ? AND deleted = 0
		GROUP BY namespace`,
		p.AccountID,
	); kErr == nil {
		defer kRows.Close()
		var maxKVUpd int64
		for kRows.Next() {
			var ns string
			var cnt, bytes int64
			var upd sql.NullInt64
			if scanErr := kRows.Scan(&ns, &cnt, &bytes, &upd); scanErr != nil {
				break
			}
			ov.PersonalState.KVCount += cnt
			ov.PersonalState.KVBytes += bytes
			ov.PersonalState.KVNamespaces[ns] = cnt
			if upd.Valid && upd.Int64 > maxKVUpd {
				maxKVUpd = upd.Int64
			}
		}
		if maxKVUpd > 0 {
			kvUpd = sql.NullInt64{Int64: maxKVUpd, Valid: true}
		}
	}
	ov.PersonalState.KVUpdatedAt = nullablePositiveInt64(kvUpd)

	var changeMaxAt sql.NullInt64
	_ = rdb.QueryRow(`SELECT MAX(created_at) FROM change_log WHERE account_id = ?`, p.AccountID).Scan(&changeMaxAt)
	ov.PersonalState.LastStateUpdatedAt = maxOptInt64(
		ov.PersonalState.ProgressUpdatedAt,
		ov.PersonalState.FavoritesUpdatedAt,
		ov.PersonalState.ListsUpdatedAt,
		ov.PersonalState.KVUpdatedAt,
		nullablePositiveInt64(changeMaxAt),
	)

	// Top-level sync summary
	ov.Sync.LastLibrarySyncAt = maxOptInt64(maxDevLibPull, maxDevLibPush, ov.Library.LastUpdatedAt)
	ov.Sync.LastStateSyncAt = maxOptInt64(maxDevState, ov.PersonalState.LastStateUpdatedAt)
	ov.Sync.LastSyncAt = maxOptInt64(maxDevSync, ov.Sync.LastLibrarySyncAt, ov.Sync.LastStateSyncAt)
	ov.Sync.TotalStorageBytes = ov.Library.StorageBytes + ov.PersonalState.KVBytes

	// Recent activity (merged & grouped by 1-minute bucket per device/kind/op)
	activities := make([]OverviewActivityItem, 0, 30)
	if aRows, aErr := rdb.Query(`
		SELECT updated_by_device_id, kind, deleted, COUNT(*), COALESCE(SUM(source_count), 0),
		       COALESCE(SUM(LENGTH(ciphertext)), 0), MAX(revision), MAX(updated_at)
		FROM account_library_records
		WHERE account_id = ? AND updated_at > 0
		GROUP BY updated_by_device_id, kind, deleted, updated_at / 60000
		ORDER BY MAX(updated_at) DESC
		LIMIT 15`,
		p.AccountID,
	); aErr == nil {
		defer aRows.Close()
		for aRows.Next() {
			var (
				devID, kind                  string
				deleted                      int
				cnt, srcCnt, bytes, maxRev, ts int64
			)
			if scanErr := aRows.Scan(&devID, &kind, &deleted, &cnt, &srcCnt, &bytes, &maxRev, &ts); scanErr != nil {
				break
			}
			op := "upsert"
			if deleted != 0 {
				op = "delete"
			}
			devName := deviceNames[devID]
			if devName == "" && devID != "" {
				devName = devID
			}
			activities = append(activities, OverviewActivityItem{
				Category:    "library",
				Kind:        kind,
				Op:          op,
				Count:       cnt,
				SourceCount: srcCnt,
				Bytes:       bytes,
				MaxRevision: maxRev,
				DeviceID:    devID,
				DeviceName:  devName,
				Timestamp:   ts,
			})
		}
	}

	if cRows, cErr := rdb.Query(`
		SELECT device_id, entity, op, COUNT(*), MAX(seq), MAX(created_at)
		FROM change_log
		WHERE account_id = ? AND created_at > 0
		GROUP BY device_id, entity, op, created_at / 60000
		ORDER BY MAX(created_at) DESC
		LIMIT 15`,
		p.AccountID,
	); cErr == nil {
		defer cRows.Close()
		for cRows.Next() {
			var (
				devID, entity, op string
				cnt, maxSeq, ts   int64
			)
			if scanErr := cRows.Scan(&devID, &entity, &op, &cnt, &maxSeq, &ts); scanErr != nil {
				break
			}
			devName := deviceNames[devID]
			if devName == "" && devID != "" {
				devName = devID
			}
			activities = append(activities, OverviewActivityItem{
				Category:   "state",
				Kind:       entity,
				Op:         op,
				Count:      cnt,
				MaxSeq:     maxSeq,
				DeviceID:   devID,
				DeviceName: devName,
				Timestamp:  ts,
			})
		}
	}

	sort.Slice(activities, func(i, j int) bool {
		if activities[i].Timestamp != activities[j].Timestamp {
			return activities[i].Timestamp > activities[j].Timestamp
		}
		if activities[i].Category != activities[j].Category {
			return activities[i].Category < activities[j].Category
		}
		return activities[i].MaxRevision+activities[i].MaxSeq > activities[j].MaxRevision+activities[j].MaxSeq
	})
	if len(activities) > 15 {
		activities = activities[:15]
	}
	ov.RecentActivity = activities

	return ov, nil
}
