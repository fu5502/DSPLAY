package api

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"
)

func (s *Server) handleGetLibraryChanges(w http.ResponseWriter, r *http.Request) {
	if s.Feed == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "feed service unavailable")
		return
	}
	p := UserPrincipalFromContext(r.Context())
	q := r.URL.Query()
	sinceSeq, err := strconv.ParseInt(strings.TrimSpace(firstNonEmpty(q.Get("since_seq"), "0")), 10, 64)
	if err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid since_seq")
		return
	}
	limit, _ := strconv.Atoi(q.Get("limit"))
	res, err := s.Feed.GetChanges(p, sinceSeq, limit)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	if s.UserData != nil {
		s.UserData.RecordDeviceStatePull(p, res.NextSinceSeq)
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":             0,
		"reset_required":   res.ResetRequired,
		"latest_seq":       res.LatestSeq,
		"min_retained_seq": res.MinRetainedSeq,
		"next_since_seq":   res.NextSinceSeq,
		"has_more":         res.HasMore,
		"changes":          res.Changes,
	})
}

func (s *Server) handleEventsSSE(w http.ResponseWriter, r *http.Request) {
	if s.Hub == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "event hub unavailable")
		return
	}
	flusher, ok := w.(http.Flusher)
	if !ok {
		writeErrCode(w, r, http.StatusInternalServerError, "internal_error", "streaming unsupported")
		return
	}
	p := UserPrincipalFromContext(r.Context())

	w.Header().Set("Content-Type", "text/event-stream; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache, no-store")
	w.Header().Set("Connection", "keep-alive")
	w.Header().Set("X-Accel-Buffering", "no")
	w.WriteHeader(http.StatusOK)

	ch, unsub := s.Hub.SubscribeAccount(p.AccountID)
	defer unsub()

	_, _ = fmt.Fprintf(w, ": connected\n\n")
	flusher.Flush()

	heartbeat := time.NewTicker(25 * time.Second)
	defer heartbeat.Stop()

	for {
		select {
		case <-r.Context().Done():
			return
		case <-heartbeat.C:
			_, _ = fmt.Fprintf(w, ": ping\n\n")
			flusher.Flush()
		case ev, open := <-ch:
			if !open {
				return
			}
			payload, _ := json.Marshal(ev)
			_, _ = fmt.Fprintf(w, "id: %d\nevent: %s\ndata: %s\n\n", ev.ID, ev.Type, string(payload))
			flusher.Flush()
		}
	}
}
