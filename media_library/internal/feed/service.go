package feed

import (
"errors"

	"io.github.fu5502/media_library/internal/account"
	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/userdata"
)

var (
	ErrUnauthorized = account.ErrUnauthorized
	ErrForbidden    = account.ErrForbidden
	ErrNotFound     = db.ErrNotFound
	ErrInvalidInput = db.ErrInvalidInput
)

type Service struct {
	store    *db.Store
	userData *userdata.Service
}

func NewService(store *db.Store, ud *userdata.Service) *Service {
	return &Service{
		store:    store,
		userData: ud,
	}
}

type ChangeEvent struct {
	Seq       int64  `json:"seq"`
	Entity    string `json:"entity"`
	EntityID  string `json:"entity_id"`
	Op        string `json:"op"`
	ChangedAt int64  `json:"changed_at"`
	Data      any    `json:"data,omitempty"`
}

type ChangesResponse struct {
	ResetRequired  bool          `json:"reset_required"`
	LatestSeq      int64         `json:"latest_seq"`
	MinRetainedSeq int64         `json:"min_retained_seq"`
	NextSinceSeq   int64         `json:"next_since_seq"`
	HasMore        bool          `json:"has_more"`
	Changes        []ChangeEvent `json:"changes"`
}

func (s *Service) GetChanges(p *account.Principal, sinceSeq int64, limit int) (ChangesResponse, error) {
	if p == nil {
		return ChangesResponse{}, ErrUnauthorized
	}
	if limit <= 0 {
		limit = 200
	}
	if limit > 1000 {
		limit = 1000
	}

	var latestSeq, minRetainedSeq int64
	if err := s.store.ReadDB().QueryRow(`
		SELECT next_change_seq, min_retained_seq
		FROM accounts WHERE id = ?`,
		p.AccountID,
	).Scan(&latestSeq, &minRetainedSeq); err != nil {
		return ChangesResponse{}, err
	}

	if sinceSeq < 0 || sinceSeq < minRetainedSeq || sinceSeq > latestSeq {
		return ChangesResponse{
			ResetRequired:  true,
			LatestSeq:      latestSeq,
			MinRetainedSeq: minRetainedSeq,
			NextSinceSeq:   latestSeq,
			HasMore:        false,
			Changes:        []ChangeEvent{},
		}, nil
	}

	query := `SELECT seq, entity, entity_id, op, created_at FROM change_log
		WHERE account_id = ? AND seq > ? AND seq <= ?`
	rows, err := s.store.ReadDB().Query(query+" ORDER BY seq ASC LIMIT ?", p.AccountID, sinceSeq, latestSeq, limit+1)
	if err != nil {
		return ChangesResponse{}, err
	}
	defer rows.Close()

	rawEvents := make([]ChangeEvent, 0)
	for rows.Next() {
		var ev ChangeEvent
		if err := rows.Scan(&ev.Seq, &ev.Entity, &ev.EntityID, &ev.Op, &ev.ChangedAt); err != nil {
			return ChangesResponse{}, err
		}
		rawEvents = append(rawEvents, ev)
	}
	if err := rows.Err(); err != nil {
		return ChangesResponse{}, err
	}

	hasMore := false
	if len(rawEvents) > limit {
		hasMore = true
		rawEvents = rawEvents[:limit]
	}

	nextSince := sinceSeq
	for i := range rawEvents {
		nextSince = rawEvents[i].Seq
		if rawEvents[i].Op == "upsert" {
			if err:=s.hydrate(p.AccountID,&rawEvents[i]);err!=nil{return ChangesResponse{},err}
		} else if rawEvents[i].Op == "delete" && rawEvents[i].Entity == "kv" {
			if scope, ns, key, ok := db.DecodeKVChangeID(rawEvents[i].EntityID); ok {
				rawEvents[i].Data = map[string]any{
					"scope":     scope,
					"namespace": ns,
					"item_key":  key,
					"deleted":   true,
				}
			}
		}
	}

	if !hasMore {
		nextSince = latestSeq
	}

	return ChangesResponse{
		ResetRequired:  false,
		LatestSeq:      latestSeq,
		MinRetainedSeq: minRetainedSeq,
		NextSinceSeq:   nextSince,
		HasMore:        hasMore,
		Changes:        rawEvents,
	}, nil
}


func (s *Service) hydrate(id string, ev *ChangeEvent) error {
 var err error
 switch ev.Entity {
 case "progress": ev.Data,err=s.userData.GetProgressByKey(id,ev.EntityID)
 case "list": ev.Data,err=s.userData.LoadListDetail(id,ev.EntityID)
 case "kv":
  scope,ns,key,ok:=db.DecodeKVChangeID(ev.EntityID)
  if !ok{return ErrInvalidInput}
  var entry userdata.KVEntryView
  entry,err=s.userData.LoadKVEntry(id,scope,ns,key)
  ev.Data=entry
  if entry.Deleted {ev.Op="delete"}
 }
 if errors.Is(err,db.ErrNotFound){ev.Op="delete";ev.Data=nil;return nil}
 return err
}
