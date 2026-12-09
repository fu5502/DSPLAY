package api

import (
	"compress/gzip"
	"compress/zlib"
	"errors"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"

	"io.github.fu5502/media_library/internal/applog"
	"io.github.fu5502/media_library/internal/crashes"
	"io.github.fu5502/media_library/internal/security"
)

const (
	crashIngestWindow   = 10 * time.Minute
	crashIngestMaxPerIP = 60
)

func (s *Server) checkCrashIngestRate(ip string) bool {
	if ip == "" {
		ip = "unknown"
	}
	now := time.Now()
	s.crashIngestRateMu.Lock()
	defer s.crashIngestRateMu.Unlock()
	if s.crashIngestRate == nil {
		s.crashIngestRate = make(map[string]*ipRateBucket)
	}
	b, ok := s.crashIngestRate[ip]
	if !ok || now.Sub(b.windowStart) >= crashIngestWindow {
		if len(s.crashIngestRate) > 1024 {
			for k, v := range s.crashIngestRate {
				if now.Sub(v.windowStart) >= 2*crashIngestWindow {
					delete(s.crashIngestRate, k)
				}
			}
		}
		s.crashIngestRate[ip] = &ipRateBucket{windowStart: now, count: 1}
		return true
	}
	b.count++
	return b.count <= crashIngestMaxPerIP
}

func readEnvelopeBody(w http.ResponseWriter, r *http.Request) ([]byte, error) {
	limited := http.MaxBytesReader(w, r.Body, crashes.MaxEnvelopeCompressedBytes+1024)
	enc := strings.ToLower(strings.TrimSpace(r.Header.Get("Content-Encoding")))
	switch enc {
	case "gzip":
		gz, err := gzip.NewReader(limited)
		if err != nil {
			return nil, err
		}
		defer gz.Close()
		raw, err := io.ReadAll(io.LimitReader(gz, crashes.MaxEnvelopeBytes+1))
		if err != nil {
			return nil, err
		}
		if len(raw) > crashes.MaxEnvelopeBytes {
			return nil, crashes.ErrPayloadTooLarge
		}
		return raw, nil
	case "deflate":
		zr, err := zlib.NewReader(limited)
		if err != nil {
			return nil, err
		}
		defer zr.Close()
		raw, err := io.ReadAll(io.LimitReader(zr, crashes.MaxEnvelopeBytes+1))
		if err != nil {
			return nil, err
		}
		if len(raw) > crashes.MaxEnvelopeBytes {
			return nil, crashes.ErrPayloadTooLarge
		}
		return raw, nil
	default:
		raw, err := io.ReadAll(io.LimitReader(limited, crashes.MaxEnvelopeBytes+1))
		if err != nil {
			return nil, err
		}
		if len(raw) > crashes.MaxEnvelopeBytes {
			return nil, crashes.ErrPayloadTooLarge
		}
		return raw, nil
	}
}

func isValidProjectID(id string) bool {
	if id == "" || len(id) > 32 {
		return false
	}
	for i := 0; i < len(id); i++ {
		c := id[i]
		if !((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_') {
			return false
		}
	}
	return true
}

func (s *Server) handleSentryEnvelope(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	projectID := strings.TrimSpace(r.PathValue("projectId"))
	if !isValidProjectID(projectID) {
		writeJSON(w, r, http.StatusNotFound, map[string]any{"detail": "project not found"})
		return
	}

	sentryKey := crashes.ParseSentryAuthKey(r)
	if !s.Crashes.ValidateIngestKey(sentryKey) {
		writeJSON(w, r, http.StatusUnauthorized, map[string]any{"detail": "invalid sentry_key"})
		return
	}

	ip := s.clientIP(r)
	if !s.checkCrashIngestRate(ip) {
		w.Header().Set("Retry-After", "60")
		writeJSON(w, r, http.StatusTooManyRequests, map[string]any{"detail": "rate limit exceeded"})
		return
	}

	raw, err := readEnvelopeBody(w, r)
	if err != nil {
		var maxErr *http.MaxBytesError
		if errors.Is(err, crashes.ErrPayloadTooLarge) || errors.As(err, &maxErr) {
			writeJSON(w, r, http.StatusRequestEntityTooLarge, map[string]any{"detail": "envelope exceeds maximum allowed size"})
			return
		}
		writeJSON(w, r, http.StatusBadRequest, map[string]any{"detail": "failed to read sentry envelope"})
		return
	}

	eventID, stored, err := s.Crashes.IngestEnvelope(projectID, raw, ip)
	if err != nil {
		if errors.Is(err, crashes.ErrPayloadTooLarge) {
			writeJSON(w, r, http.StatusRequestEntityTooLarge, map[string]any{"detail": err.Error()})
			return
		}
		if errors.Is(err, crashes.ErrInvalidEnvelope) {
			writeJSON(w, r, http.StatusBadRequest, map[string]any{"detail": err.Error()})
			return
		}
		writeMappedError(w, r, err)
		return
	}

	if stored {
		applog.Infof("crashes", "ingested event_id=%s project=%s ip=%s bytes=%d", eventID, projectID, ip, len(raw))
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"id": eventID})
}

func (s *Server) handleUploadCrashSymbolToken(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	tok := strings.TrimSpace(r.Header.Get("X-Symbol-Upload-Token"))
	if tok == "" {
		tok = strings.TrimSpace(r.URL.Query().Get("token"))
	}
	if !s.Crashes.ValidateSymbolToken(tok) {
		writeErrCode(w, r, http.StatusUnauthorized, "unauthorized", "invalid symbol upload token")
		return
	}
	s.handleSymbolMultipartUpload(w, r, "ci_token")
}

func (s *Server) handleAdminUploadCrashSymbol(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	actor := "admin"
	if p := AdminPrincipalFromContext(r.Context()); p != nil {
		actor = p.AdminID
	}
	s.handleSymbolMultipartUpload(w, r, actor)
}

func (s *Server) handleSymbolMultipartUpload(w http.ResponseWriter, r *http.Request, actor string) {
	r.Body = http.MaxBytesReader(w, r.Body, crashes.MaxSymbolFileBytes+1024*1024)
	if err := r.ParseMultipartForm(16 << 20); err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			writeErrCode(w, r, http.StatusRequestEntityTooLarge, "payload_too_large", "symbol file exceeds 64 MiB limit")
			return
		}
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid multipart form")
		return
	}

	file, header, err := r.FormFile("file")
	if err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "missing 'file' multipart field")
		return
	}
	defer file.Close()

	data, err := io.ReadAll(io.LimitReader(file, crashes.MaxSymbolFileBytes+1))
	if err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "failed to read symbol file")
		return
	}
	if len(data) > crashes.MaxSymbolFileBytes {
		writeErrCode(w, r, http.StatusRequestEntityTooLarge, "payload_too_large", "symbol file exceeds maximum allowed size")
		return
	}

	rec, resymCount, err := s.Crashes.UploadSymbol(crashes.SymbolUploadInput{
		Release:  r.FormValue("release"),
		Dist:     r.FormValue("dist"),
		Platform: r.FormValue("platform"),
		Arch:     r.FormValue("arch"),
		Filename: header.Filename,
		Data:     data,
	})
	if err != nil {
		if errors.Is(err, crashes.ErrSymbolTooLarge) {
			writeErrCode(w, r, http.StatusRequestEntityTooLarge, "payload_too_large", err.Error())
			return
		}
		writeMappedError(w, r, err)
		return
	}

	if actor != "ci_token" {
		_ = security.WriteAudit(s.Store, security.AuditEntry{
			ActorType:  "admin",
			ActorID:    actor,
			Action:     "admin.crash_symbol_uploaded",
			TargetType: "crash_symbol",
			TargetID:   rec.ID,
			Detail: map[string]any{
				"filename":       rec.Filename,
				"release":        rec.Release,
				"dist":           rec.Dist,
				"kind":           rec.Kind,
				"debug_id":       rec.DebugID,
				"resymbolicated": resymCount,
			},
			IP: s.clientIP(r),
		})
	}
	applog.Infof("crashes", "uploaded symbol id=%s file=%q release=%q dist=%q kind=%s debug_id=%s resym=%d",
		rec.ID, rec.Filename, rec.Release, rec.Dist, rec.Kind, rec.DebugID, resymCount)

	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":           0,
		"symbol":         rec,
		"resymbolicated": resymCount,
	})
}

func (s *Server) handleAdminCrashConfig(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	reveal := strings.TrimSpace(r.URL.Query().Get("reveal")) == "1" || strings.EqualFold(r.URL.Query().Get("reveal"), "true")
	cfg, err := s.Crashes.GetConfig(reveal)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":   0,
		"config": cfg,
	})
}

func (s *Server) handleAdminRotateCrashKeys(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	var req struct {
		Target string `json:"target"`
	}
	if err := decodeOptionalJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON request body")
		return
	}
	if _, _, err := s.Crashes.RotateKeys(req.Target); err != nil {
		writeMappedError(w, r, err)
		return
	}
	cfg, err := s.Crashes.GetConfig(true)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	if p := AdminPrincipalFromContext(r.Context()); p != nil {
		_ = security.WriteAudit(s.Store, security.AuditEntry{
			ActorType:  "admin",
			ActorID:    p.AdminID,
			Action:     "admin.crash_keys_rotated",
			TargetType: "crash_config",
			TargetID:   firstNonEmpty(strings.TrimSpace(req.Target), "both"),
			IP:         s.clientIP(r),
		})
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":   0,
		"config": cfg,
	})
}

func parseCrashListFilter(r *http.Request) crashes.ListFilter {
	q := r.URL.Query()
	limit, _ := strconv.Atoi(strings.TrimSpace(q.Get("limit")))
	offset, _ := strconv.Atoi(strings.TrimSpace(q.Get("offset")))

	return crashes.ListFilter{
		Platform:    q.Get("platform"),
		IsTV:        parseOptionalBoolHeader(q.Get("is_tv")),
		IsNative:    parseOptionalBoolHeader(q.Get("is_native")),
		Release:     q.Get("release"),
		Level:       q.Get("level"),
		Fingerprint: q.Get("fingerprint"),
		DateFrom:    q.Get("date_from"),
		DateTo:      q.Get("date_to"),
		TZOffsetMin: parseOptionalInt(q.Get("tz_offset")),
		Keyword:     q.Get("q"),
		Limit:       limit,
		Offset:      offset,
	}
}

func parseOptionalInt(raw string) *int {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	v, err := strconv.Atoi(trimmed)
	if err != nil {
		return nil
	}
	return &v
}

func (s *Server) handleAdminListCrashIssues(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	res, err := s.Crashes.ListIssues(parseCrashListFilter(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":      0,
		"items":     res.Items,
		"total":     res.Total,
		"platforms": res.Platforms,
		"releases":  res.Releases,
	})
}

func (s *Server) handleAdminListCrashEvents(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	res, err := s.Crashes.ListEvents(parseCrashListFilter(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":             0,
		"items":            res.Items,
		"total":            res.Total,
		"total_size_bytes": res.TotalSizeBytes,
		"platforms":        res.Platforms,
		"releases":         res.Releases,
	})
}

func (s *Server) handleAdminGetCrashEvent(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	detail, err := s.Crashes.GetEvent(r.PathValue("id"))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":  0,
		"event": detail,
	})
}

func (s *Server) handleAdminResymbolicateCrashEvent(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	detail, err := s.Crashes.ResymbolicateEvent(r.PathValue("id"))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":  0,
		"event": detail,
	})
}

func (s *Server) handleAdminDeleteCrashEvent(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	id := strings.TrimSpace(r.PathValue("id"))
	if err := s.Crashes.DeleteEvent(id); err != nil {
		writeMappedError(w, r, err)
		return
	}
	if p := AdminPrincipalFromContext(r.Context()); p != nil {
		_ = security.WriteAudit(s.Store, security.AuditEntry{
			ActorType:  "admin",
			ActorID:    p.AdminID,
			Action:     "admin.crash_event_deleted",
			TargetType: "crash_event",
			TargetID:   id,
			IP:         s.clientIP(r),
		})
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0, "ok": true})
}

func (s *Server) handleAdminDeleteCrashIssue(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	fp := strings.TrimSpace(r.PathValue("fingerprint"))
	deleted, err := s.Crashes.DeleteIssue(fp)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	if p := AdminPrincipalFromContext(r.Context()); p != nil {
		_ = security.WriteAudit(s.Store, security.AuditEntry{
			ActorType:  "admin",
			ActorID:    p.AdminID,
			Action:     "admin.crash_issue_deleted",
			TargetType: "crash_issue",
			TargetID:   fp,
			Detail:     map[string]any{"deleted": deleted},
			IP:         s.clientIP(r),
		})
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0, "deleted": deleted})
}

func (s *Server) handleAdminPruneCrashes(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	var req struct {
		OlderThanDays int    `json:"older_than_days"`
		Release       string `json:"release"`
		Fingerprint   string `json:"fingerprint"`
		All           bool   `json:"all"`
	}
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON request body")
		return
	}
	deleted, err := s.Crashes.Prune(req.OlderThanDays, req.Release, req.Fingerprint, req.All)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	if p := AdminPrincipalFromContext(r.Context()); p != nil {
		_ = security.WriteAudit(s.Store, security.AuditEntry{
			ActorType:  "admin",
			ActorID:    p.AdminID,
			Action:     "admin.crashes_pruned",
			TargetType: "crash_event",
			TargetID:   firstNonEmpty(strings.TrimSpace(req.Fingerprint), firstNonEmpty(strings.TrimSpace(req.Release), "batch")),
			Detail: map[string]any{
				"older_than_days": req.OlderThanDays,
				"release":         strings.TrimSpace(req.Release),
				"fingerprint":     strings.TrimSpace(req.Fingerprint),
				"all":             req.All,
				"deleted":         deleted,
			},
			IP: s.clientIP(r),
		})
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0, "deleted": deleted})
}

func (s *Server) handleAdminListCrashSymbols(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	items, err := s.Crashes.ListSymbols(r.URL.Query().Get("release"))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":  0,
		"items": items,
	})
}

func (s *Server) handleAdminDeleteCrashSymbol(w http.ResponseWriter, r *http.Request) {
	if s.Crashes == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "crash reporting service unavailable")
		return
	}
	id := strings.TrimSpace(r.PathValue("id"))
	if err := s.Crashes.DeleteSymbol(id); err != nil {
		writeMappedError(w, r, err)
		return
	}
	if p := AdminPrincipalFromContext(r.Context()); p != nil {
		_ = security.WriteAudit(s.Store, security.AuditEntry{
			ActorType:  "admin",
			ActorID:    p.AdminID,
			Action:     "admin.crash_symbol_deleted",
			TargetType: "crash_symbol",
			TargetID:   id,
			IP:         s.clientIP(r),
		})
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0, "ok": true})
}
