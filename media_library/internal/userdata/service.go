package userdata

import (
	"database/sql"
	"errors"
	"fmt"
	"regexp"

	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"io.github.fu5502/media_library/internal/account"
	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/events"
	"io.github.fu5502/media_library/internal/library"
)

var (
	ErrUnauthorized = account.ErrUnauthorized
	ErrForbidden    = account.ErrForbidden
	ErrNotFound     = db.ErrNotFound
	ErrInvalidInput = db.ErrInvalidInput
)

var progressKeyEpisodeSuffixPattern = regexp.MustCompile(`^(.+):s(\d+):e(\d+)$`)

func parseProgressKey(key string) (workKey string, seasonNum, episodeNum int) {
	if m := progressKeyEpisodeSuffixPattern.FindStringSubmatch(key); len(m) == 4 {
		s, err1 := strconv.Atoi(m[2])
		e, err2 := strconv.Atoi(m[3])
		if err1 == nil && err2 == nil {
			return m[1], s, e
		}
	}
	return key, -1, -1
}

type Service struct {
	store *db.Store
	hub   *events.Hub
	nowFn func() time.Time
}

func NewService(store *db.Store, hub *events.Hub) *Service {
	return &Service{
		store: store,
		hub:   hub,
		nowFn: time.Now,
	}
}

func (s *Service) SetClock(fn func() time.Time) {
	if fn != nil {
		s.nowFn = fn
	}
}

func (s *Service) appendChangeAndTouchDeviceTx(tx *sql.Tx, p *account.Principal, entity, entityID, op string, nowMs int64) (int64, error) {
	devID := ""
	if p != nil {
		devID = strings.TrimSpace(p.DeviceID)
	}
	seq, err := db.AppendAccountChangeWithDeviceTx(tx, p.AccountID, devID, entity, entityID, op, nowMs)
	if err != nil {
		return 0, err
	}
	if devID != "" {
		if _, err := tx.Exec(`
			UPDATE devices
			SET last_sync_at = MAX(COALESCE(last_sync_at, 0), ?),
			    last_state_sync_at = MAX(COALESCE(last_state_sync_at, 0), ?),
			    last_change_seq = CASE
			        WHEN last_change_seq >= ? - 1 THEN MAX(last_change_seq, ?)
			        ELSE last_change_seq
			    END
			WHERE id = ? AND account_id = ?`,
			nowMs, nowMs, seq, seq, devID, p.AccountID,
		); err != nil {
			return 0, err
		}
	}
	return seq, nil
}

// CurrentChangeSeq returns the account's current change_log head sequence number.
func (s *Service) CurrentChangeSeq(accountID string) int64 {
	id := strings.TrimSpace(accountID)
	if id == "" || s.store == nil {
		return 0
	}
	var seq int64
	if err := s.store.ReadDB().QueryRow(`SELECT next_change_seq FROM accounts WHERE id = ?`, id).Scan(&seq); err != nil {
		return 0
	}
	return seq
}

// RecordDeviceStatePull updates device personal-state sync timestamps and, when
// syncedSeq > 0, advances last_change_seq (capped at the account's current head).
func (s *Service) RecordDeviceStatePull(p *account.Principal, syncedSeq int64) {
	if s.store == nil || p == nil || p.AccountID == "" {
		return
	}
	devID := strings.TrimSpace(p.DeviceID)
	if devID == "" {
		return
	}
	nowMs := s.nowFn().UnixMilli()
	if syncedSeq > 0 {
		headSeq := s.CurrentChangeSeq(p.AccountID)
		if syncedSeq > headSeq {
			syncedSeq = headSeq
		}
	}
	if syncedSeq < 0 {
		syncedSeq = 0
	}
	_, _ = s.store.DB().Exec(`
		UPDATE devices
		SET last_sync_at = MAX(COALESCE(last_sync_at, 0), ?),
		    last_state_sync_at = MAX(COALESCE(last_state_sync_at, 0), ?),
		    last_change_seq = CASE WHEN ? > 0 THEN MAX(last_change_seq, ?) ELSE last_change_seq END
		WHERE id = ? AND account_id = ?`,
		nowMs, nowMs, syncedSeq, syncedSeq, devID, p.AccountID,
	)
}

type WatchProgressView struct {
	Applied            *bool  `json:"applied,omitempty"`
	ProgressKey        string `json:"progress_key"`
	WorkKey            string `json:"work_key,omitempty"`
	SeasonNumber       int    `json:"season_number"`
	EpisodeNumber      int    `json:"episode_number"`
	LastFileID         *int64 `json:"last_file_id,omitempty"`
	PositionMs         int64  `json:"position_ms"`
	DurationMs         *int64 `json:"duration_ms,omitempty"`
	Watched            bool   `json:"watched"`
	PlayCount          int    `json:"play_count"`
	LastPlayedAt       *int64 `json:"last_played_at,omitempty"`
	HiddenFromContinue bool   `json:"hidden_from_continue"`
	UpdatedAt          int64  `json:"updated_at"`
}

type UpsertProgressRequest struct {
	MutationID         string `json:"mutation_id,omitempty"`
	BaseUpdatedAt      *int64 `json:"base_updated_at,omitempty"`
	ProgressKey        string `json:"progress_key,omitempty"`
	WorkKey            string `json:"work_key,omitempty"`
	SeasonNumber       *int   `json:"season_number,omitempty"`
	EpisodeNumber      *int   `json:"episode_number,omitempty"`
	FileID             *int64 `json:"file_id,omitempty"`
	PositionMs         int64  `json:"position_ms"`
	DurationMs         *int64 `json:"duration_ms,omitempty"`
	Watched            *bool  `json:"watched,omitempty"`
	PlayCount          *int   `json:"play_count,omitempty"`
	HiddenFromContinue *bool  `json:"hidden_from_continue,omitempty"`
}

type FavoriteView struct {
	WorkKey   string `json:"work_key"`
	CreatedAt int64  `json:"created_at"`
}

type ListView struct {
	ID           string `json:"id"`
	AccountID    string `json:"account_id"`
	Kind         string `json:"kind"`
	Title        string `json:"title"`
	Summary      string `json:"summary,omitempty"`
	PosterSource string `json:"poster_source,omitempty"`
	TmdbID       string `json:"tmdb_id,omitempty"`
	EntryCount   int    `json:"entry_count"`
	CreatedAt    int64  `json:"created_at"`
	UpdatedAt    int64  `json:"updated_at"`
}

type ListEntryView struct {
	ListID        string `json:"list_id"`
	EntryKey      string `json:"entry_key"`
	WorkKey       string `json:"work_key"`
	SeasonNumber  int    `json:"season_number"`
	EpisodeNumber int    `json:"episode_number"`
	SortOrder     int    `json:"sort_order"`
	AddedAt       int64  `json:"added_at"`
}

type ListDetailView struct {
	ListView
	Entries []ListEntryView `json:"entries"`
}

type CreateListRequest struct {
	ClientID     string `json:"client_id,omitempty"`
	Kind         string `json:"kind"` // collection | watchlist | custom
	Title        string `json:"title"`
	Summary      string `json:"summary,omitempty"`
	PosterSource string `json:"poster_source,omitempty"`
	TmdbID       string `json:"tmdb_id,omitempty"`
	Shared       bool   `json:"shared,omitempty"`
}

type UpdateListRequest struct {
	Title        *string `json:"title,omitempty"`
	Summary      *string `json:"summary,omitempty"`
	PosterSource *string `json:"poster_source,omitempty"`
}

type AddListEntryRequest struct {
	WorkKey       string `json:"work_key"`
	SeasonNumber  *int   `json:"season_number,omitempty"`
	EpisodeNumber *int   `json:"episode_number,omitempty"`
	SortOrder     *int   `json:"sort_order,omitempty"`
}

func (s *Service) UpsertProgress(p *account.Principal, req UpsertProgressRequest) (WatchProgressView, error) {
	if p == nil {
		return WatchProgressView{}, ErrUnauthorized
	}
	if req.PositionMs < 0 {
		return WatchProgressView{}, fmt.Errorf("%w: position_ms must be >= 0", ErrInvalidInput)
	}

	workKey := strings.TrimSpace(req.WorkKey)
	sNum := -1
	eNum := -1
	if req.SeasonNumber != nil {
		sNum = *req.SeasonNumber
	}
	if req.EpisodeNumber != nil {
		eNum = *req.EpisodeNumber
	}

	var progressKey string
	var workKeySQL sql.NullString
	if workKey != "" {
		progressKey = library.BuildWorkProgressKey(workKey, sNum, eNum)
		workKeySQL = sql.NullString{String: workKey, Valid: true}
	} else if strings.TrimSpace(req.ProgressKey) != "" {
		progressKey = strings.TrimSpace(req.ProgressKey)
		if !strings.HasPrefix(progressKey, "file:") {
			baseWK := progressKey
			if idx := strings.Index(progressKey, ":s"); idx > 0 {
				baseWK = progressKey[:idx]
			}
			workKeySQL = sql.NullString{String: baseWK, Valid: true}
		}
	} else {
		return WatchProgressView{}, fmt.Errorf("%w: work_key or progress_key is required", ErrInvalidInput)
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return WatchProgressView{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var (
		prevWatched, prevPlayCount, prevHidden int
		prevFileID, prevDur                    sql.NullInt64
		prevTime                               int64
		prevMutation                           string
		exists                                 bool
	)
	qErr := tx.QueryRow(`
		SELECT watched, play_count, hidden_from_continue, last_file_id, duration_ms,updated_at,last_mutation
		FROM watch_progress
		WHERE account_id = ? AND progress_key = ?`,
		p.AccountID, progressKey,
	).Scan(&prevWatched, &prevPlayCount, &prevHidden, &prevFileID, &prevDur, &prevTime, &prevMutation)
	if qErr == nil {
		exists = true
	} else if !errors.Is(qErr, sql.ErrNoRows) {
		return WatchProgressView{}, qErr
	}

	if exists && ((req.MutationID != "" && req.MutationID == prevMutation) || (req.BaseUpdatedAt != nil && *req.BaseUpdatedAt != prevTime)) {
		if err := tx.Rollback(); err != nil {
			return WatchProgressView{}, err
		}
		current, err := s.GetProgressByKey(p.AccountID, progressKey)
		applied := req.MutationID != "" && req.MutationID == prevMutation
		current.Applied = &applied
		return current, err
	}
	if nowMs <= prevTime {
		nowMs = prevTime + 1
	}
	lastFileID := prevFileID
	if req.FileID != nil && *req.FileID > 0 {
		lastFileID = sql.NullInt64{Int64: *req.FileID, Valid: true}
	}
	dur := prevDur
	if req.DurationMs != nil && *req.DurationMs > 0 {
		dur = sql.NullInt64{Int64: *req.DurationMs, Valid: true}
	}

	watchedInt := prevWatched
	if req.Watched != nil {
		if *req.Watched {
			watchedInt = 1
		} else {
			watchedInt = 0
		}
	}
	playCount := prevPlayCount
	if req.PlayCount != nil && *req.PlayCount >= 0 {
		playCount = *req.PlayCount
	} else if watchedInt == 1 && (!exists || prevWatched == 0) {
		playCount = prevPlayCount + 1
	}

	hiddenInt := prevHidden
	if req.HiddenFromContinue != nil {
		if *req.HiddenFromContinue {
			hiddenInt = 1
		} else {
			hiddenInt = 0
		}
	} else if (req.PositionMs > 0 && watchedInt == 0) || watchedInt == 1 {
		hiddenInt = 0
	}

	if _, err := tx.Exec(`
		INSERT INTO watch_progress(
			account_id, progress_key, work_key, season_number, episode_number,
			last_file_id, position_ms, duration_ms, watched, play_count,
			last_played_at, hidden_from_continue, updated_at,last_mutation
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(account_id, progress_key) DO UPDATE SET
            last_mutation = excluded.last_mutation,
			work_key             = COALESCE(excluded.work_key, watch_progress.work_key),
			season_number        = excluded.season_number,
			episode_number       = excluded.episode_number,
			last_file_id         = excluded.last_file_id,
			position_ms          = excluded.position_ms,
			duration_ms          = excluded.duration_ms,
			watched              = excluded.watched,
			play_count           = excluded.play_count,
			last_played_at       = excluded.last_played_at,
			hidden_from_continue = excluded.hidden_from_continue,
			updated_at           = excluded.updated_at`,
		p.AccountID, progressKey, workKeySQL, sNum, eNum,
		lastFileID, req.PositionMs, dur, watchedInt, playCount,
		nowMs, hiddenInt, nowMs, req.MutationID,
	); err != nil {
		return WatchProgressView{}, err
	}

	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "progress", progressKey, "upsert", nowMs); err != nil {
		return WatchProgressView{}, err
	}
	if err := tx.Commit(); err != nil {
		return WatchProgressView{}, err
	}

	if s.hub != nil {
		s.hub.PublishToAccount(p.AccountID, "userdata.changed", map[string]any{
			"entity":       "progress",
			"progress_key": progressKey,
		})
	}
	current, err := s.GetProgressByKey(p.AccountID, progressKey)
	applied := true
	current.Applied = &applied
	return current, err
}

func (s *Service) GetProgressByKey(accountID, progressKey string) (WatchProgressView, error) {
	row := s.store.ReadDB().QueryRow(`
		SELECT progress_key, COALESCE(work_key, ''), season_number, episode_number,
		       last_file_id, position_ms, duration_ms, watched, play_count,
		       last_played_at, hidden_from_continue, updated_at
		FROM watch_progress
		WHERE account_id = ? AND progress_key = ?`,
		accountID, progressKey,
	)
	return scanProgressView(row)
}

func (s *Service) ListProgress(p *account.Principal, workKey string, limit, offset int) ([]WatchProgressView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	if limit <= 0 {
		limit = 100
	}
	if limit > 500 {
		limit = 500
	}
	if offset < 0 {
		offset = 0
	}

	var (
		rows *sql.Rows
		err  error
	)
	if strings.TrimSpace(workKey) != "" {
		rows, err = s.store.ReadDB().Query(`
			SELECT progress_key, COALESCE(work_key, ''), season_number, episode_number,
			       last_file_id, position_ms, duration_ms, watched, play_count,
			       last_played_at, hidden_from_continue, updated_at
			FROM watch_progress
			WHERE account_id = ? AND work_key = ?
			ORDER BY season_number ASC, episode_number ASC, updated_at DESC
			LIMIT ? OFFSET ?`,
			p.AccountID, strings.TrimSpace(workKey), limit, offset,
		)
	} else {
		rows, err = s.store.ReadDB().Query(`
			SELECT progress_key, COALESCE(work_key, ''), season_number, episode_number,
			       last_file_id, position_ms, duration_ms, watched, play_count,
			       last_played_at, hidden_from_continue, updated_at
			FROM watch_progress
			WHERE account_id = ?
			ORDER BY updated_at DESC
			LIMIT ? OFFSET ?`,
			p.AccountID, limit, offset,
		)
	}
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]WatchProgressView, 0)
	for rows.Next() {
		v, err := scanProgressView(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, v)
	}
	return out, rows.Err()
}

// ProgressPage orders by the immutable account-scoped key. Concurrent playback
// updates cannot move an existing record between pages. Changes after the
// snapshot baseline are replayed through the normal change feed.
func (s *Service) ProgressPage(p *account.Principal, after string, limit int) ([]WatchProgressView, string, error) {
	if p == nil {
		return nil, "", ErrUnauthorized
	}
	if limit <= 0 || limit > 500 {
		limit = 500
	}
	rows, err := s.store.ReadDB().Query(`
		SELECT progress_key, COALESCE(work_key, ''), season_number, episode_number,
		       last_file_id, position_ms, duration_ms, watched, play_count,
		       last_played_at, hidden_from_continue, updated_at
		FROM watch_progress
		WHERE account_id = ? AND progress_key > ?
		ORDER BY progress_key LIMIT ?`, p.AccountID, after, limit+1)
	if err != nil {
		return nil, "", err
	}
	defer rows.Close()
	items := make([]WatchProgressView, 0, limit)
	for rows.Next() {
		if len(items) == limit {
			return items, items[limit-1].ProgressKey, nil
		}
		item, err := scanProgressView(rows)
		if err != nil {
			return nil, "", err
		}
		items = append(items, item)
	}
	return items, "", rows.Err()
}

func (s *Service) ListContinueWatching(p *account.Principal, limit int) ([]WatchProgressView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	if limit <= 0 {
		limit = 30
	}
	if limit > 100 {
		limit = 100
	}
	rows, err := s.store.ReadDB().Query(`
		WITH ranked AS (
			SELECT progress_key, COALESCE(work_key, '') AS work_key, season_number, episode_number,
			       last_file_id, position_ms, duration_ms, watched, play_count,
			       last_played_at, hidden_from_continue, updated_at,
			       ROW_NUMBER() OVER (
			           PARTITION BY COALESCE(NULLIF(work_key, ''), progress_key)
			           ORDER BY COALESCE(last_played_at, updated_at) DESC, updated_at DESC, season_number DESC, episode_number DESC
			       ) AS rn
			FROM watch_progress
			WHERE account_id = ?
			  AND watched = 0 AND hidden_from_continue = 0 AND position_ms > 0
		)
		SELECT progress_key, work_key, season_number, episode_number,
		       last_file_id, position_ms, duration_ms, watched, play_count,
		       last_played_at, hidden_from_continue, updated_at
		FROM ranked
		WHERE rn = 1
		ORDER BY COALESCE(last_played_at, updated_at) DESC
		LIMIT ?`,
		p.AccountID, limit,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]WatchProgressView, 0)
	for rows.Next() {
		v, err := scanProgressView(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, v)
	}
	return out, rows.Err()
}

func (s *Service) HideFromContinue(p *account.Principal, progressKey string) error {
	if p == nil {
		return ErrUnauthorized
	}
	key := strings.TrimSpace(progressKey)
	if key == "" {
		return ErrInvalidInput
	}
	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	res, err := tx.Exec(`
		UPDATE watch_progress
		SET hidden_from_continue = 1, updated_at = ?
		WHERE account_id = ? AND progress_key = ?`,
		nowMs, p.AccountID, key,
	)
	if err != nil {
		return err
	}
	n, _ := res.RowsAffected()
	if n == 0 {
		if strings.HasPrefix(key, "file:") {
			return ErrNotFound
		}
		workKey, sNum, eNum := parseProgressKey(key)
		if _, err := tx.Exec(`
			INSERT INTO watch_progress(
				account_id, progress_key, work_key, season_number, episode_number,
				position_ms, watched, play_count, last_played_at, hidden_from_continue, updated_at
			) VALUES (?, ?, ?, ?, ?, 0, 0, 0, NULL, 1, ?)
			ON CONFLICT(account_id, progress_key) DO UPDATE SET
				hidden_from_continue = 1,
				updated_at           = excluded.updated_at`,
			p.AccountID, key, workKey, sNum, eNum, nowMs,
		); err != nil {
			return err
		}
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "progress", key, "upsert", nowMs); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	if s.hub != nil {
		s.hub.PublishToAccount(p.AccountID, "userdata.changed", map[string]any{
			"entity":       "progress",
			"progress_key": key,
		})
	}
	return nil
}

func (s *Service) DeleteProgress(p *account.Principal, progressKey string) error {
	if p == nil {
		return ErrUnauthorized
	}
	key := strings.TrimSpace(progressKey)
	if key == "" {
		return ErrInvalidInput
	}
	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	res, err := tx.Exec(`
		DELETE FROM watch_progress
		WHERE account_id = ? AND progress_key = ?`,
		p.AccountID, key,
	)
	if err != nil {
		return err
	}
	n, _ := res.RowsAffected()
	if n == 0 {
		return ErrNotFound
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "progress", key, "delete", nowMs); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Service) ListFavorites(p *account.Principal) ([]FavoriteView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	rows, err := s.store.ReadDB().Query(`
		SELECT work_key, created_at
		FROM favorites
		WHERE account_id = ?
		ORDER BY created_at DESC`,
		p.AccountID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]FavoriteView, 0)
	for rows.Next() {
		var f FavoriteView
		if err := rows.Scan(&f.WorkKey, &f.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, f)
	}
	return out, rows.Err()
}

func (s *Service) AddFavorite(p *account.Principal, workKey string) (FavoriteView, error) {
	if p == nil {
		return FavoriteView{}, ErrUnauthorized
	}
	wk := strings.TrimSpace(workKey)
	if wk == "" {
		return FavoriteView{}, fmt.Errorf("%w: work_key is required", ErrInvalidInput)
	}
	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return FavoriteView{}, err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`
		INSERT INTO favorites(account_id, work_key, created_at)
		VALUES (?, ?, ?)
		ON CONFLICT(account_id, work_key) DO NOTHING`,
		p.AccountID, wk, nowMs,
	); err != nil {
		return FavoriteView{}, err
	}
	var createdAt int64
	if err := tx.QueryRow(`SELECT created_at FROM favorites WHERE account_id = ? AND work_key = ?`, p.AccountID, wk).Scan(&createdAt); err != nil {
		return FavoriteView{}, err
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "favorite", wk, "upsert", nowMs); err != nil {
		return FavoriteView{}, err
	}
	if err := tx.Commit(); err != nil {
		return FavoriteView{}, err
	}
	if s.hub != nil {
		s.hub.PublishToAccount(p.AccountID, "userdata.changed", map[string]any{
			"entity":   "favorite",
			"work_key": wk,
		})
	}
	return FavoriteView{WorkKey: wk, CreatedAt: createdAt}, nil
}

func (s *Service) RemoveFavorite(p *account.Principal, workKey string) error {
	if p == nil {
		return ErrUnauthorized
	}
	wk := strings.TrimSpace(workKey)
	if wk == "" {
		return ErrInvalidInput
	}
	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	res, err := tx.Exec(`DELETE FROM favorites WHERE account_id = ? AND work_key = ?`, p.AccountID, wk)
	if err != nil {
		return err
	}
	n, _ := res.RowsAffected()
	if n > 0 {
		if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "favorite", wk, "delete", nowMs); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s *Service) ListLists(p *account.Principal, kind string) ([]ListView, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	var conds []string
	var args []any
	conds = append(conds, "l.account_id = ?")
	args = append(args, p.AccountID)
	if k := strings.TrimSpace(kind); k != "" {
		conds = append(conds, "l.kind = ?")
		args = append(args, k)
	}

	rows, err := s.store.ReadDB().Query(`
		SELECT l.id, l.account_id, l.kind, l.title,
		       COALESCE(l.summary, ''), COALESCE(l.poster_source, ''), COALESCE(l.tmdb_id, ''),
		       (SELECT COUNT(*) FROM list_entries le WHERE le.list_id = l.id),
		       l.created_at, l.updated_at
		FROM lists l
		WHERE `+strings.Join(conds, " AND ")+`
		ORDER BY l.updated_at DESC`,
		args...,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]ListView, 0)
	for rows.Next() {
		var lv ListView
		if err := rows.Scan(
			&lv.ID, &lv.AccountID, &lv.Kind, &lv.Title,
			&lv.Summary, &lv.PosterSource, &lv.TmdbID, &lv.EntryCount,
			&lv.CreatedAt, &lv.UpdatedAt,
		); err != nil {
			return nil, err
		}
		out = append(out, lv)
	}
	return out, rows.Err()
}

func (s *Service) ListListsWithEntries(p *account.Principal, kind string) ([]ListDetailView, error) {
	lists, err := s.ListLists(p, kind)
	if err != nil {
		return nil, err
	}
	out := make([]ListDetailView, 0, len(lists))
	byID := make(map[string]int, len(lists))
	placeholders := make([]string, 0, len(lists))
	args := make([]any, 0, len(lists))
	for i, lv := range lists {
		byID[lv.ID] = i
		out = append(out, ListDetailView{
			ListView: lv,
			Entries:  make([]ListEntryView, 0),
		})
		placeholders = append(placeholders, "?")
		args = append(args, lv.ID)
	}
	if len(out) == 0 {
		return out, nil
	}

	rows, err := s.store.ReadDB().Query(`
		SELECT list_id, entry_key, work_key, season_number, episode_number, sort_order, added_at
		FROM list_entries
		WHERE list_id IN (`+strings.Join(placeholders, ",")+`) AND list_id IN (SELECT id FROM lists WHERE account_id=?)
		ORDER BY list_id ASC, sort_order ASC, added_at ASC`,
		append(args, p.AccountID)...,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var e ListEntryView
		if err := rows.Scan(&e.ListID, &e.EntryKey, &e.WorkKey, &e.SeasonNumber, &e.EpisodeNumber, &e.SortOrder, &e.AddedAt); err != nil {
			return nil, err
		}
		if idx, ok := byID[e.ListID]; ok {
			out[idx].Entries = append(out[idx].Entries, e)
		}
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for i := range out {
		out[i].EntryCount = len(out[i].Entries)
	}
	return out, nil
}

func (s *Service) publishListChanged(accountID, listID, op string) {
	if s.hub == nil {
		return
	}
	evData := map[string]any{
		"entity":  "list",
		"list_id": listID,
		"op":      op,
	}
	s.hub.PublishToAccount(accountID, "userdata.changed", evData)
}

func (s *Service) CreateList(p *account.Principal, req CreateListRequest) (ListView, error) {
	if p == nil {
		return ListView{}, ErrUnauthorized
	}
	title := strings.TrimSpace(req.Title)
	if title == "" {
		return ListView{}, fmt.Errorf("%w: title is required", ErrInvalidInput)
	}
	kind := strings.ToLower(strings.TrimSpace(req.Kind))
	if kind == "" {
		kind = "custom"
	}
	listID := uuid.NewString()
	if req.ClientID != "" {
		parsed, err := uuid.Parse(req.ClientID)
		if err != nil {
			return ListView{}, ErrInvalidInput
		}
		listID = parsed.String()
	}
	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return ListView{}, err
	}
	defer func() { _ = tx.Rollback() }()

	if req.ClientID != "" {
		var owner string
		err := tx.QueryRow("SELECT account_id FROM lists WHERE id=?", listID).Scan(&owner)
		if err == nil {
			if owner != p.AccountID {
				return ListView{}, ErrForbidden
			}
			if err := tx.Rollback(); err != nil {
				return ListView{}, err
			}
			det, err := s.GetList(p, listID)
			return det.ListView, err
		}
		if !errors.Is(err, sql.ErrNoRows) {
			return ListView{}, err
		}
	}
	if _, err := tx.Exec(`
        INSERT INTO lists(id, account_id, kind, title, summary, poster_source, tmdb_id, created_at, updated_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		listID, p.AccountID, kind, title,
		nullableStr(req.Summary), nullableStr(req.PosterSource), nullableStr(req.TmdbID),
		nowMs, nowMs,
	); err != nil {
		return ListView{}, err
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "list", listID, "upsert", nowMs); err != nil {
		return ListView{}, err
	}
	if err := tx.Commit(); err != nil {
		return ListView{}, err
	}

	det, err := s.GetList(p, listID)
	if err != nil {
		return ListView{}, err
	}
	s.publishListChanged(p.AccountID, listID, "upsert")
	return det.ListView, nil
}

func (s *Service) GetList(p *account.Principal, listID string) (ListDetailView, error) {
	if p == nil {
		return ListDetailView{}, ErrUnauthorized
	}
	return s.LoadListDetail(p.AccountID, listID)
}

func (s *Service) LoadListDetail(accountID, listID string) (ListDetailView, error) {
	var det ListDetailView
	err := s.store.ReadDB().QueryRow(`
		SELECT l.id, l.account_id, l.kind, l.title,
		       COALESCE(l.summary, ''), COALESCE(l.poster_source, ''), COALESCE(l.tmdb_id, ''),
		       l.created_at, l.updated_at
		FROM lists l
		WHERE l.id = ? AND l.account_id = ?`,
		listID, accountID,
	).Scan(
		&det.ID, &det.AccountID, &det.Kind, &det.Title,
		&det.Summary, &det.PosterSource, &det.TmdbID,
		&det.CreatedAt, &det.UpdatedAt,
	)
	if errors.Is(err, sql.ErrNoRows) {
		return ListDetailView{}, ErrNotFound
	}
	if err != nil {
		return ListDetailView{}, err
	}

	rows, err := s.store.ReadDB().Query(`
		SELECT list_id, entry_key, work_key, season_number, episode_number, sort_order, added_at
		FROM list_entries
		WHERE list_id = ? AND list_id IN (SELECT id FROM lists WHERE account_id=?)
		ORDER BY sort_order ASC, added_at ASC`,
		listID, accountID,
	)
	if err != nil {
		return ListDetailView{}, err
	}
	defer rows.Close()

	det.Entries = make([]ListEntryView, 0)
	for rows.Next() {
		var e ListEntryView
		if err := rows.Scan(&e.ListID, &e.EntryKey, &e.WorkKey, &e.SeasonNumber, &e.EpisodeNumber, &e.SortOrder, &e.AddedAt); err != nil {
			return ListDetailView{}, err
		}
		det.Entries = append(det.Entries, e)
	}
	det.EntryCount = len(det.Entries)
	return det, rows.Err()
}

func (s *Service) UpdateList(p *account.Principal, listID string, req UpdateListRequest) (ListView, error) {
	if p == nil {
		return ListView{}, ErrUnauthorized
	}
	det, err := s.GetList(p, listID)
	if err != nil {
		return ListView{}, err
	}

	title := det.Title
	if req.Title != nil {
		title = strings.TrimSpace(*req.Title)
		if title == "" {
			return ListView{}, fmt.Errorf("%w: title cannot be empty", ErrInvalidInput)
		}
	}
	summary := det.Summary
	if req.Summary != nil {
		summary = strings.TrimSpace(*req.Summary)
	}
	poster := det.PosterSource
	if req.PosterSource != nil {
		poster = strings.TrimSpace(*req.PosterSource)
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return ListView{}, err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`
		UPDATE lists SET title = ?, summary = ?, poster_source = ?, updated_at = ?
		WHERE id = ? AND account_id = ?`,
		title, nullableStr(summary), nullableStr(poster), nowMs, listID, p.AccountID,
	); err != nil {
		return ListView{}, err
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "list", listID, "upsert", nowMs); err != nil {
		return ListView{}, err
	}
	if err := tx.Commit(); err != nil {
		return ListView{}, err
	}

	updated, err := s.GetList(p, listID)
	if err != nil {
		return ListView{}, err
	}
	s.publishListChanged(p.AccountID, listID, "upsert")
	return updated.ListView, nil
}

func (s *Service) DeleteList(p *account.Principal, listID string) error {
	if p == nil {
		return ErrUnauthorized
	}
	_, err := s.GetList(p, listID)
	if err != nil {
		return err
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`DELETE FROM lists WHERE id = ? AND account_id = ?`, listID, p.AccountID); err != nil {
		return err
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "list", listID, "delete", nowMs); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	s.publishListChanged(p.AccountID, listID, "delete")
	return nil
}

func (s *Service) AddListEntry(p *account.Principal, listID string, req AddListEntryRequest) (ListEntryView, error) {
	if p == nil {
		return ListEntryView{}, ErrUnauthorized
	}
	wk := strings.TrimSpace(req.WorkKey)
	if wk == "" {
		return ListEntryView{}, fmt.Errorf("%w: work_key is required", ErrInvalidInput)
	}
	det, err := s.GetList(p, listID)
	if err != nil {
		return ListEntryView{}, err
	}

	sNum := -1
	eNum := -1
	if req.SeasonNumber != nil {
		sNum = *req.SeasonNumber
	}
	if req.EpisodeNumber != nil {
		eNum = *req.EpisodeNumber
	}
	entryKey := library.BuildWorkProgressKey(wk, sNum, eNum)
	sortOrder := det.EntryCount
	if req.SortOrder != nil {
		sortOrder = *req.SortOrder
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return ListEntryView{}, err
	}
	defer func() { _ = tx.Rollback() }()
	var owned bool
	if err := tx.QueryRow("SELECT EXISTS(SELECT 1 FROM lists WHERE id=? AND account_id=?)", listID, p.AccountID).Scan(&owned); err != nil {
		return ListEntryView{}, err
	}
	if !owned {
		return ListEntryView{}, ErrNotFound
	}

	if _, err := tx.Exec(`
		INSERT INTO list_entries(list_id, entry_key, work_key, season_number, episode_number, sort_order, added_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(list_id, entry_key) DO UPDATE SET
			sort_order = excluded.sort_order`,
		listID, entryKey, wk, sNum, eNum, sortOrder, nowMs,
	); err != nil {
		return ListEntryView{}, err
	}
	if _, err := tx.Exec(`UPDATE lists SET updated_at = ? WHERE id = ?`, nowMs, listID); err != nil {
		return ListEntryView{}, err
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "list", listID, "upsert", nowMs); err != nil {
		return ListEntryView{}, err
	}
	if err := tx.Commit(); err != nil {
		return ListEntryView{}, err
	}

	s.publishListChanged(p.AccountID, listID, "upsert")
	return ListEntryView{
		ListID:        listID,
		EntryKey:      entryKey,
		WorkKey:       wk,
		SeasonNumber:  sNum,
		EpisodeNumber: eNum,
		SortOrder:     sortOrder,
		AddedAt:       nowMs,
	}, nil
}

func (s *Service) RemoveListEntry(p *account.Principal, listID, entryKey string) error {
	if p == nil {
		return ErrUnauthorized
	}
	_, err := s.GetList(p, listID)
	if err != nil {
		return err
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	var owned bool
	if err := tx.QueryRow("SELECT EXISTS(SELECT 1 FROM lists WHERE id=? AND account_id=?)", listID, p.AccountID).Scan(&owned); err != nil {
		return err
	}
	if !owned {
		return ErrNotFound
	}

	res, err := tx.Exec(`DELETE FROM list_entries WHERE list_id = ? AND entry_key = ?`, listID, strings.TrimSpace(entryKey))
	if err != nil {
		return err
	}
	n, _ := res.RowsAffected()
	if n == 0 {
		return ErrNotFound
	}
	if _, err := tx.Exec(`UPDATE lists SET updated_at = ? WHERE id = ?`, nowMs, listID); err != nil {
		return err
	}
	if _, err := s.appendChangeAndTouchDeviceTx(tx, p, "list", listID, "upsert", nowMs); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	s.publishListChanged(p.AccountID, listID, "upsert")
	return nil
}

type rowScanner interface {
	Scan(dest ...any) error
}

func scanProgressView(r rowScanner) (WatchProgressView, error) {
	var (
		v                WatchProgressView
		fileID, dur, lpa sql.NullInt64
		watched, hidden  int
	)
	if err := r.Scan(
		&v.ProgressKey, &v.WorkKey, &v.SeasonNumber, &v.EpisodeNumber,
		&fileID, &v.PositionMs, &dur, &watched, &v.PlayCount,
		&lpa, &hidden, &v.UpdatedAt,
	); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return WatchProgressView{}, ErrNotFound
		}
		return WatchProgressView{}, err
	}
	v.Watched = watched != 0
	v.HiddenFromContinue = hidden != 0
	if fileID.Valid {
		val := fileID.Int64
		v.LastFileID = &val
	}
	if dur.Valid {
		val := dur.Int64
		v.DurationMs = &val
	}
	if lpa.Valid {
		val := lpa.Int64
		v.LastPlayedAt = &val
	}
	return v, nil
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

func nullableStr(s string) *string {
	t := strings.TrimSpace(s)
	if t == "" {
		return nil
	}
	return &t
}
