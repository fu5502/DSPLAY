package api

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"io.github.fu5502/media_library/internal/library"
)

const accountMetaRateLimitPerMin = 120

func (s *Server) requireUserMetadataQuota(next http.HandlerFunc) http.HandlerFunc {
	return s.requireUser(func(w http.ResponseWriter, r *http.Request) {
		p := UserPrincipalFromContext(r.Context())
		if p == nil {
			writeErrCode(w, r, http.StatusUnauthorized, "unauthorized", "authentication required")
			return
		}
		if s.metaLimiter != nil && !s.metaLimiter.AllowWindow("account_meta:"+p.AccountID, accountMetaRateLimitPerMin, time.Minute) {
			writeErrCode(w, r, http.StatusTooManyRequests, "rate_limited", "account metadata rate limit exceeded")
			return
		}
		next(w, r)
	})
}

func (s *Server) handleUserMetadataSearch(w http.ResponseWriter, r *http.Request) {
	q := strings.TrimSpace(r.URL.Query().Get("q"))
	if q == "" {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "q is required")
		return
	}
	kind := strings.TrimSpace(r.URL.Query().Get("kind"))
	provider := strings.TrimSpace(r.URL.Query().Get("provider"))
	if provider == "" {
		provider = "all"
	}
	lang := strings.TrimSpace(r.URL.Query().Get("lang"))
	year, _ := strconv.Atoi(strings.TrimSpace(r.URL.Query().Get("year")))
	refresh := r.URL.Query().Get("refresh") == "1" || strings.EqualFold(r.URL.Query().Get("refresh"), "true")

	results, err := s.searchMetadataCandidates(r.Context(), q, kind, provider, year, lang, refresh)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	cfg := s.Store.GetServerSettings()
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":               0,
		"results":            results,
		"image_base":         cfg.TmdbImageBase,
		"artwork_proxy_path": "/api/v1/metadata/artwork",
		"proxy_images":       cfg.ProxyImages,
	})
}

func (s *Server) handleUserMetadataWork(w http.ResponseWriter, r *http.Request) {
	provider := normalizePublicProvider(firstNonEmpty(r.PathValue("provider"), r.URL.Query().Get("provider")))
	kind := normalizePublicWorkKind(firstNonEmpty(r.PathValue("kind"), r.URL.Query().Get("kind")))
	id := strings.TrimSpace(firstNonEmpty(r.PathValue("id"), r.URL.Query().Get("id")))
	if provider == "" || id == "" {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "provider and id are required")
		return
	}
	cfg := s.Store.GetServerSettings()
	lang := strings.TrimSpace(r.URL.Query().Get("lang"))
	if lang == "" {
		lang = cfg.ScraperLang
	}
	refresh := r.URL.Query().Get("refresh") == "1" || strings.EqualFold(r.URL.Query().Get("refresh"), "true")

	work, err := s.Meta.GetWork(r.Context(), provider, kind, id, lang, refresh)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":               0,
		"work":               work,
		"image_base":         cfg.TmdbImageBase,
		"artwork_proxy_path": "/api/v1/metadata/artwork",
		"proxy_images":       cfg.ProxyImages,
	})
}

func (s *Server) handleUserMetadataSeason(w http.ResponseWriter, r *http.Request) {
	provider := normalizePublicProvider(firstNonEmpty(r.PathValue("provider"), r.URL.Query().Get("provider")))
	id := strings.TrimSpace(firstNonEmpty(r.PathValue("id"), r.URL.Query().Get("id")))
	seasonStr := strings.TrimSpace(firstNonEmpty(r.PathValue("season"), r.URL.Query().Get("season")))
	seasonNum, err := strconv.Atoi(seasonStr)
	if provider == "" || id == "" || err != nil || seasonNum < 0 {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "valid provider, id and season are required")
		return
	}
	cfg := s.Store.GetServerSettings()
	lang := strings.TrimSpace(r.URL.Query().Get("lang"))
	if lang == "" {
		lang = cfg.ScraperLang
	}
	refresh := r.URL.Query().Get("refresh") == "1" || strings.EqualFold(r.URL.Query().Get("refresh"), "true")

	season, err := s.Meta.GetSeason(r.Context(), provider, id, seasonNum, lang, refresh)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":               0,
		"season":             season,
		"image_base":         cfg.TmdbImageBase,
		"artwork_proxy_path": "/api/v1/metadata/artwork",
		"proxy_images":       cfg.ProxyImages,
	})
}

func (s *Server) handleUserMetadataPerson(w http.ResponseWriter, r *http.Request) {
	provider := normalizePublicProvider(firstNonEmpty(r.PathValue("provider"), r.URL.Query().Get("provider")))
	if provider == "" {
		provider = "tmdb"
	}
	id := strings.TrimSpace(firstNonEmpty(r.PathValue("id"), r.URL.Query().Get("id")))
	if id == "" {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "id is required")
		return
	}
	cfg := s.Store.GetServerSettings()
	lang := strings.TrimSpace(r.URL.Query().Get("lang"))
	if lang == "" {
		lang = cfg.ScraperLang
	}
	refresh := r.URL.Query().Get("refresh") == "1" || strings.EqualFold(r.URL.Query().Get("refresh"), "true")

	person, err := s.Meta.GetPerson(r.Context(), provider, id, lang, refresh)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":               0,
		"person":             person,
		"image_base":         cfg.TmdbImageBase,
		"artwork_proxy_path": "/api/v1/metadata/artwork",
		"proxy_images":       cfg.ProxyImages,
	})
}

func (s *Server) handleUserMetadataIdentify(w http.ResponseWriter, r *http.Request) {
	var req library.PublicIdentifyRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	res, err := s.Scraper.IdentifyPublic(r.Context(), req)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	cfg := s.Store.GetServerSettings()
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":               0,
		"matched":            res.Matched,
		"kind":               res.Kind,
		"work_key":           res.WorkKey,
		"source":             res.Source,
		"bridged_from":       res.BridgedFrom,
		"implied_season":     res.ImpliedSeason,
		"work":               res.Work,
		"image_base":         cfg.TmdbImageBase,
		"artwork_proxy_path": "/api/v1/metadata/artwork",
		"proxy_images":       cfg.ProxyImages,
	})
}

func firstNonEmpty(a, b string) string {
	if strings.TrimSpace(a) != "" {
		return strings.TrimSpace(a)
	}
	return strings.TrimSpace(b)
}
