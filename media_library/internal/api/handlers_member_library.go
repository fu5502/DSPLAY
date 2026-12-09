package api

import (
	"net/http"
	"strconv"
	"strings"
	"io.github.fu5502/media_library/internal/userdata"
)

func (s *Server) handleAccountLibrary(w http.ResponseWriter, r *http.Request) {
	if s.UserData == nil {
		writeErrCode(w, r, 503, "unavailable", "library unavailable")
		return
	}
	p := UserPrincipalFromContext(r.Context())
	if r.Method == http.MethodGet {
		var after int64
		if raw := r.URL.Query().Get("after"); raw != "" {
			var err error
			after, err = strconv.ParseInt(raw, 10, 64)
			if err != nil || after < 0 {
				writeMappedError(w, r, userdata.ErrInvalidInput)
				return
			}
		}
		scope := strings.TrimSpace(r.URL.Query().Get("scope"))
		switch scope {
		case "":
			items, more, err := s.UserData.AccountLibraryPageWithLimit(p, after)
			if err != nil {
				writeMappedError(w, r, err)
				return
			}
			writeJSON(w, r, 200, map[string]any{"code": 0, "items": items, "more": more})
		case "config":
			items, more, err := s.UserData.AccountLibraryConfigPage(p, after)
			if err != nil {
				writeMappedError(w, r, err)
				return
			}
			writeJSON(w, r, 200, map[string]any{"code": 0, "scope": "config", "items": items, "more": more})
		default:
			writeMappedError(w, r, userdata.ErrInvalidInput)
		}
		return
	}
	var input struct {
		After *int64                   `json:"after"`
		Items []userdata.LibraryRecord `json:"items"`
	}
	if err := decodeJSON(w, r, &input); err != nil {
		writeErrCode(w, r, 400, "invalid_input", "invalid records")
		return
	}
	var after []int64
	if input.After != nil {
		after = append(after, *input.After)
	}
	acks, err := s.UserData.MergeAccountLibrary(p, input.Items, after...)
	if err == userdata.ErrLibraryAdvanced {
		writeJSON(w, r, 200, map[string]any{"code": 0, "retry": true})
		return
	}
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, 200, map[string]any{"code": 0, "acks": acks})
}
