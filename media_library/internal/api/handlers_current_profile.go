package api

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"net/http"
)

func (s *Server) handleCurrentProfile(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	var name, avatar string
	if err := s.Store.ReadDB().QueryRow("SELECT COALESCE(NULLIF(nickname,''),username),avatar FROM accounts WHERE id=?", p.AccountID).Scan(&name, &avatar); err != nil {
		writeMappedError(w, r, err)
		return
	}
	fields := map[string]string{"id": p.AccountID, "nickname": name, "avatar": avatar}
	data, _ := json.Marshal(fields)
	etag := fmt.Sprintf("\"%x\"", sha256.Sum256(data))
	w.Header().Set("ETag", etag)
	w.Header().Set("Cache-Control", "private, no-cache")
	if r.Header.Get("If-None-Match") == etag {
		w.WriteHeader(http.StatusNotModified)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0, "account": fields})
}
