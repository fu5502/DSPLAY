package api

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"errors"
	"html/template"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"time"

	"io.github.fu5502/media_library/internal/applog"
	"io.github.fu5502/media_library/internal/drive"
)

type driveGrantPayload struct {
	Account    string `json:"account"`
	Provider   string `json:"provider"`
	Subject    string `json:"subject"`
	Label      string `json:"label"`
	Access     string `json:"access_token"`
	Refresh    string `json:"refresh_token"`
	Expires    int64  `json:"expires_at"`
	Space      string `json:"space,omitempty"`
	FNClientID string `json:"fn_client_id,omitempty"`
	FNSignKey  string `json:"fn_sign_key,omitempty"`
	FNApp      string `json:"fn_app,omitempty"`
}

func randomDriveState() string {
	var b [32]byte
	rand.Read(b[:])
	return base64.RawURLEncoding.EncodeToString(b[:])
}
func (s *Server) driveSeal(v any) (string, error) {
	b, e := json.Marshal(v)
	if e != nil {
		return "", e
	}
	return s.Store.Vault().Seal(string(b))
}
func (s *Server) driveOpen(value string, v any) error {
	plain, e := s.Store.Vault().Open(value)
	if e != nil {
		return e
	}
	return json.Unmarshal([]byte(plain), v)
}
func (s *Server) driveApp(p string) (drive.App, error) {
	var a drive.App
	var sealed string
	e := s.Store.ReadDB().QueryRow("SELECT settings FROM drive_apps WHERE provider=?", p).Scan(&sealed)
	if e == nil {
		e = s.driveOpen(sealed, &a)
	}
	return a, e
}
func driveErrors(w http.ResponseWriter, r *http.Request, e error) {
	switch {
	case errors.Is(e, sql.ErrNoRows):
		writeErrCode(w, r, 404, "not_found", "网盘连接或授权会话不存在")
	case errors.Is(e, drive.ErrSigningConfig):
		writeErrCode(w, r, 409, "missing_config", e.Error())
	case errors.Is(e, drive.ErrRate):
		writeErrCode(w, r, 429, "rate_limited", e.Error())
	case errors.Is(e, drive.ErrExpired):
		writeErrCode(w, r, 409, "reauthorize", "请重新授权网盘账号")
	case errors.Is(e, drive.ErrUpstream):
		writeErrCode(w, r, 502, "drive_error", e.Error())
	default:
		writeErrCode(w, r, 500, "drive_error", "无法保存或读取网盘配置")
	}
}
func (s *Server) driveAdmin(w http.ResponseWriter, r *http.Request) {
	if r.Method == "GET" {
		out := map[string]any{}
		for _, p := range drive.Providers {
			a, e := s.driveApp(p)
			if e != nil && !errors.Is(e, sql.ErrNoRows) {
				driveErrors(w, r, e)
				return
			}
			if p == drive.FN && a.FNApp == "" {
				a.FNApp = drive.DefaultFNApp
			}
			out[p] = map[string]any{"client_id": a.ClientID, "fn_app": a.FNApp, "origin": a.Origin, "secret_set": a.Secret != "", "callback": a.Callback(p)}
		}
		writeJSON(w, r, 200, map[string]any{"providers": out})
		return
	}
	if !s.requireSecureTransport(w, r) {
		return
	}
	p := r.PathValue("provider")
	var a drive.App
	if !slices.Contains(drive.Providers, p) || decodeJSON(w, r, &a) != nil {
		writeErrCode(w, r, 400, "invalid", "网盘配置无效")
		return
	}
	old, e := s.driveApp(p)
	if e != nil && !errors.Is(e, sql.ErrNoRows) {
		driveErrors(w, r, e)
		return
	}
	if a.Secret == "" && (p != drive.FN || a.ClientID != "") {
		a.Secret = old.Secret
	}
	a.Origin = strings.TrimRight(strings.TrimSpace(a.Origin), "/")
	if p == drive.FN && a.FNApp == "" {
		a.FNApp = drive.DefaultFNApp
	}
	validKeys := a.ClientID != "" && a.Secret != "" || p == drive.FN && a.ClientID == "" && a.Secret == ""
	u, e := url.Parse(a.Origin)
	if e != nil || u.Scheme != "https" || u.Hostname() == "" || u.User != nil || u.Path != "" || u.RawQuery != "" || u.Fragment != "" || !validKeys {
		writeErrCode(w, r, 400, "invalid", "请填写 HTTPS 回调站点及该网盘的应用凭据")
		return
	}
	sealed, e := s.driveSeal(a)
	if e == nil {
		_, e = s.Store.DB().Exec("INSERT INTO drive_apps(provider,settings) VALUES(?,?) ON CONFLICT(provider) DO UPDATE SET settings=excluded.settings", p, sealed)
	}
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	writeJSON(w, r, 200, map[string]any{"code": 0})
}
func (s *Server) driveStart(w http.ResponseWriter, r *http.Request) {
	if !s.requireSecureTransport(w, r) {
		return
	}
	p := r.PathValue("provider")
	a, e := s.driveApp(p)
	if errors.Is(e, sql.ErrNoRows) {
		writeErrCode(w, r, 409, "not_configured", "请管理员先在后台配置该网盘的应用与回调地址")
		return
	}
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	owner := UserPrincipalFromContext(r.Context()).AccountID
	expected := strings.TrimSpace(r.URL.Query().Get("account"))
	if len(expected) > 256 {
		writeErrCode(w, r, 400, "invalid", "账号标识无效")
		return
	}
	id, state, verifier := randomDriveState(), randomDriveState(), randomDriveState()
	now := time.Now().Unix()
	_, e = s.Store.DB().Exec("DELETE FROM drive_logins WHERE expires<=?", now)
	if e == nil {
		_, e = s.Store.DB().Exec("INSERT INTO drive_logins(id,owner,provider,state,verifier,status,expires,expected) VALUES(?,?,?,?,?,'pending',?,?)", id, owner, p, state, verifier, now+600, expected)
	}
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, 200, map[string]any{"id": id, "url": a.Origin + "/api/v1/drive/oauth/" + p + "/begin?id=" + id, "expires_in": 600})
}
func (s *Server) drivePoll(w http.ResponseWriter, r *http.Request) {
	owner := UserPrincipalFromContext(r.Context()).AccountID
	if r.Method == "DELETE" {
		res, e := s.Store.DB().Exec("UPDATE drive_logins SET status='denied',result='',verifier='',nonce='' WHERE id=? AND owner=? AND status IN ('pending','started','complete')", r.PathValue("id"), owner)
		if e != nil {
			driveErrors(w, r, e)
			return
		}
		n, _ := res.RowsAffected()
		if n != 1 {
			writeErrCode(w, r, 409, "finished", "本次授权已处理")
			return
		}
		writeJSON(w, r, 200, map[string]int{"code": 0})
		return
	}
	now := time.Now().Unix()
	id := r.PathValue("id")
	tx, e := s.Store.DB().BeginTx(r.Context(), nil)
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	defer tx.Rollback()
	var status, result string
	e = tx.QueryRowContext(r.Context(), "SELECT status,result FROM drive_logins WHERE owner=? AND id=? AND expires>?", owner, id, now).Scan(&status, &result)
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	if status != "complete" {
		_ = tx.Commit()
		w.Header().Set("Cache-Control", "no-store")
		writeJSON(w, r, 200, map[string]any{"status": status})
		return
	}
	res, e := tx.ExecContext(r.Context(), "DELETE FROM drive_logins WHERE id=? AND owner=? AND status='complete' AND expires>?", id, owner, now)
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	if n, _ := res.RowsAffected(); n != 1 {
		driveErrors(w, r, sql.ErrNoRows)
		return
	}
	if e = tx.Commit(); e != nil {
		driveErrors(w, r, e)
		return
	}
	var payload driveGrantPayload
	if e = s.driveOpen(result, &payload); e != nil {
		driveErrors(w, r, e)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, 200, map[string]any{
		"status":  "complete",
		"account": payload.Subject,
		"grant":   payload,
	})
}

func (s *Server) driveRefresh(w http.ResponseWriter, r *http.Request) {
	if !s.requireSecureTransport(w, r) {
		return
	}
	p := r.PathValue("provider")
	if !slices.Contains(drive.Providers, p) {
		writeErrCode(w, r, 400, "invalid", "网盘类型无效")
		return
	}
	a, e := s.driveApp(p)
	if errors.Is(e, sql.ErrNoRows) {
		writeErrCode(w, r, 409, "not_configured", "请管理员先在后台配置该网盘的应用与回调地址")
		return
	}
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	var req struct {
		RefreshToken string `json:"refresh_token"`
	}
	if decodeJSON(w, r, &req) != nil || strings.TrimSpace(req.RefreshToken) == "" {
		writeErrCode(w, r, 400, "invalid", "缺少 refresh_token")
		return
	}
	g, e := s.Drive.Exchange(r.Context(), p, a, "", "", drive.Grant{Refresh: strings.TrimSpace(req.RefreshToken)})
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	resp := map[string]any{
		"access_token":  g.Access,
		"refresh_token": g.Refresh,
		"expires_at":    g.Expires,
	}
	if p == drive.FN {
		remote := drive.Remote{Client: s.Drive, Provider: p, App: a, Grant: g}
		fnClientID, fnSignKey := remote.FNKeys()
		fnApp := a.FNApp
		if fnApp == "" {
			fnApp = drive.DefaultFNApp
		}
		if fnClientID != "" {
			resp["fn_client_id"] = fnClientID
		}
		if fnSignKey != "" {
			resp["fn_sign_key"] = fnSignKey
		}
		resp["fn_app"] = fnApp
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, 200, resp)
}
var driveResultPage = template.Must(template.New("result").Parse(`<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{{.Title}} - DSPLAY</title>
<style>
  :root { color-scheme: light dark; }
  body {
    margin: 0; min-height: 100vh; display: grid; place-items: center; padding: 24px;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif;
    background: #0e0f12; color: #ededed;
  }
  .card {
    max-width: 420px; width: 100%; padding: 28px 24px; border-radius: 16px;
    background: #15171c; border: 1px solid rgba(255,255,255,0.12); box-sizing: border-box;
    text-align: center;
  }
  .badge {
    width: 48px; height: 48px; border-radius: 999px; margin: 0 auto 16px;
    display: grid; place-items: center; font-size: 22px; font-weight: 700;
    background: {{if .OK}}rgba(56,189,248,0.16){{else}}rgba(248,113,113,0.16){{end}};
    color: {{if .OK}}#38bdf8{{else}}#f87171{{end}};
  }
  h1 { margin: 0 0 8px; font-size: 18px; font-weight: 600; }
  p { margin: 0; font-size: 14px; line-height: 1.6; }
  .sub { margin-top: 12px; font-size: 13px; color: rgba(237,237,237,0.65); }
  .btn {
    margin-top: 18px; display: inline-flex; align-items: center; justify-content: center;
    padding: 9px 20px; border-radius: 999px; border: 1px solid rgba(255,255,255,0.16);
    background: rgba(56,189,248,0.16); color: #38bdf8; font-size: 14px; font-weight: 600;
    cursor: pointer; transition: background 0.15s ease;
  }
  .btn:hover { background: rgba(56,189,248,0.26); }
  @media (prefers-color-scheme: light) {
    body { background: #f7f7f8; color: #111111; }
    .card { background: #ffffff; border-color: rgba(0,0,0,0.1); }
    .sub { color: rgba(17,17,17,0.65); }
    .btn { border-color: rgba(0,0,0,0.12); background: rgba(2,132,199,0.1); color: #0284c7; }
    .btn:hover { background: rgba(2,132,199,0.18); }
  }
</style>
</head>
<body>
  <main class="card">
    <div class="badge">{{if .OK}}✓{{else}}!{{end}}</div>
    <h1>{{.Title}}</h1>
    <p>{{.Message}}</p>
    {{if .OK}}
    <p class="sub" id="countdown">页面将在 <strong id="sec">5</strong> 秒后自动关闭…</p>
    <button type="button" class="btn" id="closeBtn">立即关闭</button>
    <script nonce="{{.Nonce}}">
      (function () {
        var remaining = 5;
        var sec = document.getElementById('sec');
        var countdown = document.getElementById('countdown');
        var btn = document.getElementById('closeBtn');
        function tryClose() {
          window.close();
          setTimeout(function () {
            if (!window.closed && countdown) {
              countdown.textContent = '浏览器限制了自动关闭，请手动关闭此标签页并返回 DSPLAY。';
            }
          }, 350);
        }
        if (btn) {
          btn.addEventListener('click', tryClose);
        }
        var timer = setInterval(function () {
          remaining -= 1;
          if (remaining <= 0) {
            clearInterval(timer);
            if (sec) sec.textContent = '0';
            tryClose();
            return;
          }
          if (sec) sec.textContent = String(remaining);
        }, 1000);
      })();
    </script>
    {{else}}
    <p class="sub">你可以关闭此页面并返回 DSPLAY 重试。</p>
    {{end}}
  </main>
</body>
</html>`))

func drivePage(w http.ResponseWriter, code int, text string) {
	ok := code >= 200 && code < 300
	title := "授权未完成"
	csp := "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'"
	nonce := ""
	if ok {
		title = "授权成功"
		var rawNonce [16]byte
		_, _ = rand.Read(rawNonce[:])
		nonce = base64.RawURLEncoding.EncodeToString(rawNonce[:])
		csp = "default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-" + nonce + "'; frame-ancestors 'none'"
	}
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("Referrer-Policy", "no-referrer")
	w.Header().Set("Content-Security-Policy", csp)
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(code)
	_ = driveResultPage.Execute(w, struct {
		OK      bool
		Title   string
		Message string
		Nonce   string
	}{OK: ok, Title: title, Message: text, Nonce: nonce})
}

// A browser can authorize several accounts of the same provider in separate tabs.
// FN swaps its request nonce for an exchange nonce on callback, so FN binds the
// browser session with a provider-scoped cookie instead of hashing the nonce.
func driveCookieName(provider, proof string) string {
	if provider == drive.FN {
		return "ttdrive_" + provider
	}
	hash := sha256.Sum256([]byte(proof))
	return "ttdrive_" + provider + "_" + base64.RawURLEncoding.EncodeToString(hash[:16])
}

func isBrowserPrefetch(r *http.Request) bool {
	if strings.Contains(strings.ToLower(r.Header.Get("Sec-Purpose")), "prefetch") {
		return true
	}
	return strings.EqualFold(r.Header.Get("Purpose"), "prefetch")
}

func (s *Server) driveBegin(w http.ResponseWriter, r *http.Request) {
	if isBrowserPrefetch(r) {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	p := r.PathValue("provider")
	id := r.URL.Query().Get("id")
	var state, verifier string
	now := time.Now().Unix()
	e := s.Store.ReadDB().QueryRow(
		"SELECT state,verifier FROM drive_logins WHERE id=? AND provider=? AND status IN ('pending','started') AND expires>?",
		id, p, now,
	).Scan(&state, &verifier)
	if e != nil {
		drivePage(w, 400, "授权链接已失效，请在 DSPLAY 重新开始。")
		return
	}
	a, e := s.driveApp(p)
	if e != nil {
		drivePage(w, 409, "应用配置不可用。")
		return
	}
	link, nonce, e := s.Drive.Authorize(r.Context(), p, a, state, verifier)
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	res, e := s.Store.DB().Exec(
		"UPDATE drive_logins SET status='started',nonce=? WHERE id=? AND status IN ('pending','started') AND expires>?",
		nonce, id, now,
	)
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	rows, _ := res.RowsAffected()
	if rows != 1 {
		drivePage(w, 409, "该授权会话已结束，请在 DSPLAY 重新开始。")
		return
	}
	cookieProof := state
	if p == drive.FN {
		cookieProof = nonce
	}
	http.SetCookie(w, &http.Cookie{Name: driveCookieName(p, cookieProof), Value: state, Path: "/api/v1/drive/oauth/" + p + "/callback", HttpOnly: true, Secure: true, SameSite: http.SameSiteLaxMode, MaxAge: 600})
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("Referrer-Policy", "no-referrer")
	http.Redirect(w, r, link, http.StatusFound)
}
func (s *Server) driveCallback(w http.ResponseWriter, r *http.Request) {
	p := r.PathValue("provider")
	q := r.URL.Query()
	proof := q.Get("state")
	if p == drive.FN {
		proof = q.Get("nonce")
	}
	if proof == "" {
		drivePage(w, 400, "授权未完成，请返回 DSPLAY 重新开始。")
		return
	}
	ck, e := r.Cookie(driveCookieName(p, proof))
	if e != nil || ck.Value == "" {
		drivePage(w, 400, "请在发起授权的浏览器完成回调。")
		return
	}
	state := ck.Value
	if p != drive.FN && state != q.Get("state") {
		drivePage(w, 400, "授权状态不匹配。")
		return
	}
	var id, owner, verifier, expected string
	now := time.Now().Unix()
	e = s.Store.ReadDB().QueryRow("SELECT id,owner,verifier,expected FROM drive_logins WHERE state=? AND provider=? AND status='started' AND expires>?", state, p, now).Scan(&id, &owner, &verifier, &expected)
	if e != nil {
		drivePage(w, 400, "授权已使用或已过期。")
		return
	}
	code := q.Get("code")
	if p == drive.FN {
		code = q.Get("nonce")
		if q.Get("error") == "" && code == "" {
			drivePage(w, 400, "飞牛未返回授权凭证。")
			return
		}
	}
	res, e := s.Store.DB().Exec("UPDATE drive_logins SET status='exchanging' WHERE id=? AND status='started' AND expires>?", id, now)
	if e != nil {
		driveErrors(w, r, e)
		return
	}
	n, _ := res.RowsAffected()
	if n != 1 {
		drivePage(w, 409, "该授权已处理。")
		return
	}
	http.SetCookie(w, &http.Cookie{Name: ck.Name, Path: "/api/v1/drive/oauth/" + p + "/callback", HttpOnly: true, Secure: true, MaxAge: -1})
	if code == "" || q.Get("error") != "" {
		_, _ = s.Store.DB().Exec("UPDATE drive_logins SET status='denied' WHERE id=?", id)
		drivePage(w, 400, "已取消网盘授权。")
		return
	}
	if e = s.finishDriveLogin(r.Context(), p, owner, id, code, verifier, expected); e != nil {
		applog.Warnf("drive", "oauth %s finish failed: %v", p, e)
		if errors.Is(e, errWrongDriveAccount) {
			_, _ = s.Store.DB().Exec("UPDATE drive_logins SET status='wrong_account' WHERE id=?", id)
			drivePage(w, 409, e.Error())
			return
		}
		if errors.Is(e, drive.ErrSigningConfig) {
			_, _ = s.Store.DB().Exec("UPDATE drive_logins SET status='missing_config' WHERE id=?", id)
			drivePage(w, 409, e.Error())
			return
		}
		_, _ = s.Store.DB().Exec("UPDATE drive_logins SET status='failed' WHERE id=?", id)
		drivePage(w, 502, "网盘授权未完成，请检查应用权限和回调地址，再回到 DSPLAY 重试。")
		return
	}
	drivePage(w, 200, "授权成功，请返回 DSPLAY 继续操作。")
}

var errWrongDriveAccount = errors.New("请选择原挂载绑定的网盘账号")

func (s *Server) finishDriveLogin(ctx context.Context, p, owner, id, code, verifier, expected string) error {
	a, e := s.driveApp(p)
	if e != nil {
		return e
	}
	g, e := s.Drive.Exchange(ctx, p, a, code, verifier, drive.Grant{})
	if e != nil {
		return e
	}
	remote := drive.Remote{Client: s.Drive, Provider: p, App: a, Grant: g}
	subject, label, space, e := remote.Identity(ctx)
	if e != nil {
		return e
	}
	if expected != "" && expected != subject {
		return errWrongDriveAccount
	}
	payload := driveGrantPayload{
		Account:  subject,
		Provider: p,
		Subject:  subject,
		Label:    label,
		Access:   g.Access,
		Refresh:  g.Refresh,
		Expires:  g.Expires,
		Space:    space,
	}
	if p == drive.FN {
		payload.FNClientID, payload.FNSignKey = remote.FNKeys()
		payload.FNApp = a.FNApp
		if payload.FNApp == "" {
			payload.FNApp = drive.DefaultFNApp
		}
	}
	sealed, e := s.driveSeal(payload)
	if e != nil {
		return e
	}
	shortExpiry := time.Now().Unix() + 120
	_, e = s.Store.DB().ExecContext(
		ctx,
		"UPDATE drive_logins SET status='complete',result=?,verifier='',nonce='',expires=MIN(expires, ?) WHERE id=?",
		sealed,
		shortExpiry,
		id,
	)
	return e
}
