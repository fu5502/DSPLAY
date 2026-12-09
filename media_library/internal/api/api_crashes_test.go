package api

import (
	"bytes"
	"compress/gzip"
	"encoding/json"
	"fmt"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"io.github.fu5502/media_library/internal/crashes"
	"io.github.fu5502/media_library/internal/db"
)

func doEnvelopeReq(srv *Server, path, remoteAddr string, headers map[string]string, body []byte, gz bool) *httptest.ResponseRecorder {
	var payload bytes.Buffer
	if gz {
		gw := gzip.NewWriter(&payload)
		_, _ = gw.Write(body)
		_ = gw.Close()
	} else {
		payload.Write(body)
	}
	req := httptest.NewRequest(http.MethodPost, path, &payload)
	if remoteAddr != "" {
		req.RemoteAddr = remoteAddr
	} else {
		req.RemoteAddr = "198.51.100.55:12345"
	}
	req.Header.Set("Content-Type", "application/x-sentry-envelope")
	if gz {
		req.Header.Set("Content-Encoding", "gzip")
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	rec := httptest.NewRecorder()
	srv.Mux.ServeHTTP(rec, req)
	return rec
}

func TestCrashesEnvelopeIngestAdminAndSymbolUploadAPI(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	adminTok := mustLoginReadyAdmin(t, srv)
	userTok, _, _ := mustRegisterAndLoginDevice(t, srv, "crash_user", db.DeviceClassDesktop, "10.10.0.5:1000", true)

	// 1. User token rejected from admin crash endpoints
	if res := doJSONReq(srv, http.MethodGet, "/api/admin/crashes/config", userTok, "", nil, nil); res.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for user token on crash config, got %d", res.Code)
	}

	// 2. Admin fetches generated config + upload token
	cfgRes := doJSONReq(srv, http.MethodGet, "/api/admin/crashes/config?reveal=1", adminTok, "127.0.0.1:2000", nil, nil)
	if cfgRes.Code != http.StatusOK {
		t.Fatalf("admin crash config failed: %d %s", cfgRes.Code, cfgRes.Body.String())
	}
	var cfgParsed struct {
		Code   int                 `json:"code"`
		Config crashes.CrashConfig `json:"config"`
	}
	_ = json.Unmarshal(cfgRes.Body.Bytes(), &cfgParsed)
	if cfgParsed.Config.IngestKey == "" || cfgParsed.Config.SymbolToken == "" {
		t.Fatalf("expected auto-generated ingest_key and symbol_token: %+v", cfgParsed.Config)
	}
	ingestKey := cfgParsed.Config.IngestKey
	symToken := cfgParsed.Config.SymbolToken

	now := time.Date(2026, 12, 5, 16, 0, 0, 0, time.UTC)
	srv.Crashes.SetClock(func() time.Time { return now })

	// 3. Invalid sentry_key must be rejected with 401
	badEnv := []byte(`{"event_id":"11111111111111111111111111111111"}` + "\n" + `{"type":"event","length":2}` + "\n{}")
	badRes := doEnvelopeReq(srv, "/api/1/envelope/", "203.0.113.10:5000", map[string]string{
		"X-Sentry-Auth": "Sentry sentry_version=7, sentry_key=wrongkey",
	}, badEnv, false)
	if badRes.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on wrong sentry_key, got %d", badRes.Code)
	}

	// 4. Session-only envelope returns 200 OK and stores 0 events
	sessEnv := []byte(`{"sent_at":"2026-12-05T16:00:00Z"}` + "\n" + `{"type":"session","length":14}` + "\n" + `{"sid":"abc"}` + "\n")
	sessRes := doEnvelopeReq(srv, "/api/1/envelope/", "203.0.113.10:5000", map[string]string{
		"X-Sentry-Auth": "Sentry sentry_version=7, sentry_key=" + ingestKey,
	}, sessEnv, false)
	if sessRes.Code != http.StatusOK {
		t.Fatalf("expected 200 for session envelope, got %d %s", sessRes.Code, sessRes.Body.String())
	}

	// 5. Gzipped crash event envelope succeeds with Sentry {"id": ...} contract
	ev1JSON := `{"event_id":"deadbeefdeadbeefdeadbeefdeadbeef","timestamp":"2026-12-05T16:00:00Z","level":"fatal","platform":"dart","release":"dsplay@2.26.45+92b2f6a","dist":"github-android-apk","contexts":{"os":{"name":"Android","version":"13"},"device":{"model":"N1"}},"exception":{"values":[{"type":"StateError","value":"Surface destroyed","mechanism":{"type":"FlutterError","handled":false},"stacktrace":{"frames":[{"function":"PlayerWidget.build","filename":"package:dsplay/player.dart","lineno":99,"in_app":true}]}}]}}`
	env1 := []byte(fmt.Sprintf("{\"event_id\":\"deadbeefdeadbeefdeadbeefdeadbeef\"}\n{\"type\":\"event\",\"length\":%d}\n%s\n", len(ev1JSON), ev1JSON))
	okRes := doEnvelopeReq(srv, "/api/1/envelope/", "203.0.113.11:5000", map[string]string{
		"X-Sentry-Auth": "Sentry sentry_version=7, sentry_key=" + ingestKey,
	}, env1, true)
	if okRes.Code != http.StatusOK {
		t.Fatalf("gzipped envelope upload failed: %d %s", okRes.Code, okRes.Body.String())
	}
	var envResp struct {
		ID string `json:"id"`
	}
	_ = json.Unmarshal(okRes.Body.Bytes(), &envResp)
	if envResp.ID != "deadbeefdeadbeefdeadbeefdeadbeef" {
		t.Fatalf("unexpected sentry response body: %s", okRes.Body.String())
	}

	// Also verify query ?sentry_key= and no trailing slash
	ev2JSON := `{"event_id":"cafebabecafebabecafebabecafebabe","timestamp":"2026-12-05T16:05:00Z","level":"fatal","platform":"dart","release":"dsplay@2.26.45+92b2f6a","dist":"github-android-apk","contexts":{"os":{"name":"Android","version":"13"},"device":{"model":"Shield"}},"exception":{"values":[{"type":"StateError","value":"Surface destroyed","mechanism":{"type":"FlutterError","handled":false},"stacktrace":{"frames":[{"function":"PlayerWidget.build","filename":"package:dsplay/player.dart","lineno":99,"in_app":true}]}}]}}`
	env2 := []byte(fmt.Sprintf("{\"event_id\":\"cafebabecafebabecafebabecafebabe\"}\n{\"type\":\"event\",\"length\":%d}\n%s\n", len(ev2JSON), ev2JSON))
	okRes2 := doEnvelopeReq(srv, "/api/1/envelope?sentry_key="+ingestKey, "203.0.113.12:5000", nil, env2, false)
	if okRes2.Code != http.StatusOK {
		t.Fatalf("query-auth envelope failed: %d %s", okRes2.Code, okRes2.Body.String())
	}

	// 6. Admin issues list aggregates both events under 1 issue across 2 devices
	issuesRes := doJSONReq(srv, http.MethodGet, "/api/admin/crashes/issues", adminTok, "127.0.0.1:2000", nil, nil)
	if issuesRes.Code != http.StatusOK {
		t.Fatalf("list crash issues failed: %d %s", issuesRes.Code, issuesRes.Body.String())
	}
	var issuesParsed struct {
		Total int                  `json:"total"`
		Items []crashes.IssueGroup `json:"items"`
	}
	_ = json.Unmarshal(issuesRes.Body.Bytes(), &issuesParsed)
	if issuesParsed.Total != 1 || issuesParsed.Items[0].EventCount != 2 || issuesParsed.Items[0].DeviceCount != 2 {
		t.Fatalf("unexpected grouped issues: %+v", issuesParsed)
	}

	// 7. CI symbol upload endpoint with X-Symbol-Upload-Token
	var mpBuf bytes.Buffer
	mw := multipart.NewWriter(&mpBuf)
	_ = mw.WriteField("release", "dsplay@2.26.45+92b2f6a")
	_ = mw.WriteField("dist", "github-android-apk")
	_ = mw.WriteField("platform", "android")
	fw, _ := mw.CreateFormFile("file", "obfuscation.map.json")
	_, _ = fw.Write([]byte(`["PlayerStateError","StateError"]`))
	_ = mw.Close()

	symReq := httptest.NewRequest(http.MethodPost, "/api/v1/crash-symbols/upload", &mpBuf)
	symReq.RemoteAddr = "198.51.100.88:443"
	symReq.Header.Set("Content-Type", mw.FormDataContentType())
	symReq.Header.Set("X-Symbol-Upload-Token", symToken)
	symRec := httptest.NewRecorder()
	srv.Mux.ServeHTTP(symRec, symReq)
	if symRec.Code != http.StatusOK || !strings.Contains(symRec.Body.String(), `"obfuscation_map"`) {
		t.Fatalf("CI symbol upload failed: %d %s", symRec.Code, symRec.Body.String())
	}

	// 8. Get detail & resymbolicate manually
	resymRes := doJSONReq(srv, http.MethodPost, "/api/admin/crashes/deadbeefdeadbeefdeadbeefdeadbeef/resymbolicate", adminTok, "127.0.0.1:2000", nil, nil)
	if resymRes.Code != http.StatusOK || !strings.Contains(resymRes.Body.String(), "PlayerStateError") {
		t.Fatalf("manual resymbolicate failed: %d %s", resymRes.Code, resymRes.Body.String())
	}

	// 9. Key rotation invalidates previous ingestKey
	rotRes := doJSONReq(srv, http.MethodPost, "/api/admin/crashes/rotate-keys", adminTok, "127.0.0.1:2000", nil, map[string]any{
		"target": "ingest",
	})
	if rotRes.Code != http.StatusOK {
		t.Fatalf("rotate keys failed: %d %s", rotRes.Code, rotRes.Body.String())
	}
	afterRot := doEnvelopeReq(srv, "/api/1/envelope/", "203.0.113.11:5000", map[string]string{
		"X-Sentry-Auth": "Sentry sentry_version=7, sentry_key=" + ingestKey,
	}, env1, false)
	if afterRot.Code != http.StatusUnauthorized {
		t.Fatalf("expected old ingestKey to be rejected after rotation, got %d", afterRot.Code)
	}

	// 10. Prune all crash events
	pruneRes := doJSONReq(srv, http.MethodPost, "/api/admin/crashes/prune", adminTok, "127.0.0.1:2000", nil, map[string]any{"all": true})
	if pruneRes.Code != http.StatusOK || !strings.Contains(pruneRes.Body.String(), `"deleted":2`) {
		t.Fatalf("prune crashes failed: %d %s", pruneRes.Code, pruneRes.Body.String())
	}
}
