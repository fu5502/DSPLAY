package api

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"io.github.fu5502/media_library/internal/drive"
)

type driveTransport func(*http.Request) (*http.Response, error)

func (f driveTransport) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

// Only the vendor is simulated. Requests exercise the public router, SQLite,
// vault encryption, stateless token delivery, and stateless refresh forwarding.
func TestStatelessDriveOAuthAndRefresh(t *testing.T) {
	const commonToken = `{"access_token":"access-initial","refresh_token":"refresh-initial","expires_in":3600}`
	const newToken = `{"access_token":"access-rotated","refresh_token":"refresh-rotated","expires_in":3600}`
	cases := []struct{ p, idPath, idBody, wrongIDBody, wantSpace string }{
		{drive.FN, "/open/v1/user/info", `{"data":{"user_id":"55","nickname":"movies"}}`, `{"data":{"user_id":"99","nickname":"other"}}`, ""},
		{drive.P115, "/open/user/info", `{"data":{"user_id":55,"user_name":"movies"}}`, `{"data":{"user_id":99,"user_name":"other"}}`, ""},
		{drive.P123, "/api/v1/user/info", `{"data":{"uid":55,"nickname":"movies"}}`, `{"data":{"uid":99,"nickname":"other"}}`, ""},
		{drive.One, "/v1.0/me/drive", `{"id":"55","owner":{"user":{"displayName":"movies"}}}`, `{"id":"99","owner":{"user":{"displayName":"other"}}}`, ""},
		{drive.Ali, "/adrive/v1.0/user/getDriveInfo", `{"user_id":"55","name":"movies","default_drive_id":"space"}`, `{"user_id":"99","name":"other","default_drive_id":"space2"}`, "space"},
		{drive.Baidu, "/rest/2.0/xpan/nas", `{"uk":55,"netdisk_name":"movies"}`, `{"uk":99,"netdisk_name":"other"}`, ""},
	}
	for _, tc := range cases {
		t.Run(tc.p, func(t *testing.T) {
			srv, store, _ := newTestAPIServer(t, "")
			srv.SetAllowInsecureCredentials(true)
			admin := mustReadyAdminToken(t, srv)
			token, owner, _ := mustRegisterAndLoginDevice(t, srv, "viewer", "desktop", "127.0.0.1:1001", true)
			other, _, _ := mustRegisterAndLoginDevice(t, srv, "other", "phone", "127.0.0.1:1002", true)
			type body = map[string]any
			call := func(method, path, auth string, data any, want int) (body, string) {
				t.Helper()
				rec := doJSONReq(srv, method, path, auth, "", nil, data)
				if rec.Code != want {
					t.Fatalf("%s %s = %d, want %d: %s", method, path, rec.Code, want, rec.Body)
				}
				var out body
				_ = json.Unmarshal(rec.Body.Bytes(), &out)
				return out, rec.Body.String()
			}
			authorize := "/api/v1/drive/oauth/" + tc.p
			config := body{"origin": "https://dsplay.example", "client_id": "test-client", "secret": "test-secret"}
			if tc.p == drive.FN {
				delete(config, "client_id")
				delete(config, "secret")
			}
			call("PUT", "/api/admin/drive-apps/"+tc.p, admin, config, 200)
			exchanges := 0
			useWrongIdentity := false
			forceRefreshExpired := false
			srv.Drive.HTTP.Transport = driveTransport(func(r *http.Request) (*http.Response, error) {
				path := r.URL.Path
				response := ""
				headers := http.Header{}
				status := 200
				switch path {
				case "/api/v1/oauth/getAuthUrl":
					var v body
					if err := json.NewDecoder(r.Body).Decode(&v); err != nil || v["trimAppId"] != drive.DefaultFNApp || v["redirectUrlToFrontend"] != "https://dsplay.example"+authorize+"/callback" {
						t.Fatal("incorrect FN grant request")
					}
					response = `{"code":0,"data":{"authUrlWithNonce":"https://pan.quark.cn/auth?state=test--trimNonce__fixture-nonce"}}`
				case tc.idPath:
					response = tc.idBody
					if useWrongIdentity {
						response = tc.wrongIDBody
					}
					if tc.p == drive.FN && (r.Header.Get("x-pan-client-id") != "issued-client" || r.Header.Get("x-pan-token") == "") {
						t.Fatal("missing issued FN signing metadata")
					}
				default:
					if r.Method != "POST" || !strings.Contains(strings.ToLower(path), "token") {
						t.Fatalf("unexpected provider route %s", path)
					}
					if forceRefreshExpired {
						return &http.Response{
							StatusCode: 401,
							Header:     headers,
							Body:       io.NopCloser(strings.NewReader(`{"error":"invalid_grant"}`)),
							Request:    r,
						}, nil
					}
					fields := map[string]string{}
					switch tc.p {
					case drive.Ali, drive.FN:
						var payload map[string]any
						if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
							t.Fatal(err)
						}
						for key, v := range payload {
							if str, ok := v.(string); ok {
								fields[key] = str
							}
						}
					case drive.P123:
						for k, values := range r.URL.Query() {
							fields[k] = values[0]
						}
					default:
						if err := r.ParseForm(); err != nil {
							t.Fatal(err)
						}
						for k, values := range r.PostForm {
							fields[k] = values[0]
						}
					}
					if tc.p == drive.FN {
						if fields["trimAppId"] != drive.DefaultFNApp || (exchanges == 0 && !strings.HasSuffix(fields["nonce"], "-nonce")) || (exchanges == 1 && fields["refreshToken"] != "refresh-initial") {
							t.Fatal("unexpected FN token parameters")
						}
					} else {
						if exchanges == 0 && (fields["code"] != "example" || fields["client_secret"] != "test-secret" || fields["redirect_uri"] != "https://dsplay.example"+authorize+"/callback") {
							t.Fatal("incorrect authorization code request")
						}
						if exchanges == 0 && tc.p == drive.One && len(fields["code_verifier"]) < 43 {
							t.Fatal("missing PKCE verifier")
						}
						if exchanges == 1 && (fields["refresh_token"] != "refresh-initial" || (tc.p != drive.P115 && fields["client_secret"] != "test-secret")) {
							t.Fatal("incorrect refresh request")
						}
					}
					exchanges++
					response = commonToken
					if exchanges == 2 {
						response = newToken
					}
					if tc.p == drive.P115 {
						response = `{"data":` + response + "}"
					}
					if tc.p == drive.FN {
						if path == "/api/v1/oauth/exchangeToken" {
							response = `{"data":{"accessToken":"access-initial","refreshToken":"refresh-initial","appId":"issued-client","signKey":"issued-key","expiresIn":3600}}`
						} else {
							response = `{"data":{"tokenInfo":{"accessToken":"access-rotated","refreshToken":"refresh-rotated","expiresIn":3600}}}`
						}
					}
				}
				return &http.Response{StatusCode: status, Header: headers, Body: io.NopCloser(strings.NewReader(response)), Request: r}, nil
			})

			flow, _ := call("POST", authorize+"/start", token, nil, 200)
			loginID := flow["id"].(string)
			begin, _ := url.Parse(flow["url"].(string))
			poll := "/api/v1/drive/logins/" + loginID
			call("GET", poll, other, nil, 404)
			visit := func(method, path, form string, cookie *http.Cookie) *httptest.ResponseRecorder {
				t.Helper()
				req := httptest.NewRequest(method, path, strings.NewReader(form))
				if form != "" {
					req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
				}
				if cookie != nil {
					req.AddCookie(cookie)
				}
				rec := httptest.NewRecorder()
				srv.Mux.ServeHTTP(rec, req)
				return rec
			}
			prefetchReq := httptest.NewRequest("GET", begin.RequestURI(), nil)
			prefetchReq.Header.Set("Sec-Purpose", "prefetch")
			prefetchRec := httptest.NewRecorder()
			srv.Mux.ServeHTTP(prefetchRec, prefetchReq)
			if prefetchRec.Code != http.StatusNoContent {
				t.Fatalf("prefetch: %d", prefetchRec.Code)
			}
			firstRedirect := visit("GET", begin.RequestURI(), "", nil)
			if firstRedirect.Code != http.StatusFound {
				t.Fatalf("first authorize: %d %s", firstRedirect.Code, firstRedirect.Body)
			}
			redirect := visit("GET", begin.RequestURI(), "", nil)
			if redirect.Code != http.StatusFound {
				t.Fatalf("authorize: %d %s", redirect.Code, redirect.Body)
			}
			cookie := redirect.Result().Cookies()[0]
			dest, _ := redirect.Result().Location()
			if tc.p == drive.One && (dest.Query().Get("code_challenge") == "" || !strings.Contains(dest.Path, "/consumers/")) {
				t.Fatal("personal OneDrive PKCE missing")
			}
			callback := authorize + "/callback?code=example&state=" + dest.Query().Get("state")
			if tc.p == drive.FN {
				callback = authorize + "/callback?nonce=exchange-nonce"
				if rec := visit("GET", callback, "", nil); rec.Code != 400 {
					t.Fatal("missing cookie accepted for FN")
				}
			}
			wrongCookie := cookie
			if tc.p == drive.FN {
				wrongCookie = nil
			}
			if rec := visit("GET", authorize+"/callback?nonce=wrong&code=example&state=wrong", "", wrongCookie); rec.Code != 400 {
				t.Fatal("wrong state accepted")
			} else {
				errCSP := rec.Header().Get("Content-Security-Policy")
				if strings.Contains(errCSP, "script-src") || strings.Contains(rec.Body.String(), "<script") {
					t.Fatalf("error page must not include script-src or <script>: csp=%q body=%s", errCSP, rec.Body.String())
				}
			}
			if rec := visit("GET", callback, "", cookie); rec.Code != 200 {
				t.Fatalf("callback: %d %s", rec.Code, rec.Body)
			} else {
				okCSP := rec.Header().Get("Content-Security-Policy")
				okBody := rec.Body.String()
				const prefix = "script-src 'nonce-"
				idx := strings.Index(okCSP, prefix)
				if idx < 0 {
					t.Fatalf("success page missing script-src nonce CSP: %q", okCSP)
				}
				rest := okCSP[idx+len(prefix):]
				nonce, _, ok := strings.Cut(rest, "'")
				if !ok || nonce == "" {
					t.Fatalf("malformed nonce in CSP: %q", okCSP)
				}
				if !strings.Contains(okBody, `<script nonce="`+nonce+`">`) ||
					!strings.Contains(okBody, `id="countdown"`) ||
					!strings.Contains(okBody, `id="closeBtn"`) ||
					!strings.Contains(okBody, `window.close()`) {
					t.Fatalf("success page missing countdown/auto-close elements: %s", okBody)
				}
			}
			if rec := visit("GET", callback, "", cookie); rec.Code != 400 {
				t.Fatal("callback reused")
			}

			// Stored payload in drive_logins must be sealed and bound to owner.
			var sealed string
			if err := store.DB().QueryRow("SELECT result FROM drive_logins WHERE id=? AND owner=?", loginID, owner).Scan(&sealed); err != nil {
				t.Fatal(err)
			}
			if strings.Contains(sealed, "refresh-initial") {
				t.Fatal("expected sealed grant in drive_logins")
			}

			// First poll delivers grant and immediately deletes login row (burn-on-read).
			result, rawPoll := call("GET", poll, token, nil, 200)
			if result["status"] != "complete" || result["account"] != "55" {
				t.Fatalf("poll: %v", result)
			}
			if strings.Contains(rawPoll, "test-secret") {
				t.Fatalf("poll response leaked OAuth client_secret: %s", rawPoll)
			}
			grant, ok := result["grant"].(map[string]any)
			if !ok {
				t.Fatalf("missing grant payload: %v", result)
			}
			if grant["provider"] != tc.p || grant["subject"] != "55" || grant["label"] != "movies" ||
				grant["access_token"] != "access-initial" || grant["refresh_token"] != "refresh-initial" {
				t.Fatalf("unexpected grant payload: %v", grant)
			}
			if tc.wantSpace != "" && grant["space"] != tc.wantSpace {
				t.Fatalf("space = %v, want %s", grant["space"], tc.wantSpace)
			}
			if tc.p == drive.FN {
				if grant["fn_client_id"] != "issued-client" || grant["fn_sign_key"] != "issued-key" || grant["fn_app"] != drive.DefaultFNApp {
					t.Fatalf("missing FN signing keys in grant: %v", grant)
				}
			} else if _, hasKey := grant["fn_sign_key"]; hasKey {
				t.Fatalf("non-FN grant must not carry fn_sign_key: %v", grant)
			}

			// Second poll must 404 because the login session is burned on read.
			call("GET", poll, token, nil, 404)

			// Removed legacy drive_accounts endpoints must return 404.
			call("GET", "/api/v1/drive/accounts", token, nil, 404)

			// Stateless refresh forwards refresh_token and returns new tokens without persisting anything.
			refreshed, rawRefresh := call("POST", authorize+"/refresh", token, body{"refresh_token": "refresh-initial"}, 200)
			if strings.Contains(rawRefresh, "test-secret") {
				t.Fatalf("refresh leaked OAuth client_secret: %s", rawRefresh)
			}
			if refreshed["access_token"] != "access-rotated" || refreshed["refresh_token"] != "refresh-rotated" {
				t.Fatalf("unexpected refresh response: %v", refreshed)
			}
			if tc.p == drive.FN && refreshed["fn_app"] != drive.DefaultFNApp {
				t.Fatalf("missing FN metadata on refresh: %v", refreshed)
			}
			if exchanges != 2 {
				t.Fatalf("exchanges = %d, want 2", exchanges)
			}

			// Expired refresh token maps cleanly to 409 reauthorize.
			forceRefreshExpired = true
			call("POST", authorize+"/refresh", token, body{"refresh_token": "refresh-rotated"}, 409)
			forceRefreshExpired = false

			// Re-authorizing with expected account mismatch yields wrong_account.
			mismatchFlow, _ := call("POST", authorize+"/start?account=55", token, nil, 200)
			mismatchBegin, _ := url.Parse(mismatchFlow["url"].(string))
			mismatchRedirect := visit("GET", mismatchBegin.RequestURI(), "", nil)
			mismatchCookie := mismatchRedirect.Result().Cookies()[0]
			mismatchDest, _ := mismatchRedirect.Result().Location()
			mismatchCallback := authorize + "/callback?code=example&state=" + mismatchDest.Query().Get("state")
			if tc.p == drive.FN {
				mismatchCallback = authorize + "/callback?nonce=mismatch-nonce"
			}
			exchanges = 0
			useWrongIdentity = true
			rec := visit("GET", mismatchCallback, "", mismatchCookie)
			if rec.Code != 409 {
				t.Fatalf("expected 409 wrong_account, got %d %s", rec.Code, rec.Body)
			}
			mismatchPoll, _ := call("GET", "/api/v1/drive/logins/"+mismatchFlow["id"].(string), token, nil, 200)
			if mismatchPoll["status"] != "wrong_account" {
				t.Fatalf("expected wrong_account status, got %v", mismatchPoll)
			}

			// Cancelling both pending and completed sessions discards any stored result.
			cancelled, _ := call("POST", authorize+"/start", token, nil, 200)
			cancelledURL, _ := url.Parse(cancelled["url"].(string))
			cancelPath := "/api/v1/drive/logins/" + cancelled["id"].(string)
			call("DELETE", cancelPath, token, nil, 200)
			if visit("GET", cancelledURL.RequestURI(), "", nil).Code != 400 {
				t.Fatal("cancelled login was reusable")
			}
			st, _ := call("GET", cancelPath, token, nil, 200)
			if st["status"] != "denied" {
				t.Fatalf("expected denied status, got %v", st)
			}

			// Cancelling after completion wipes sealed result before poll.
			useWrongIdentity = false
			exchanges = 0
			completedThenCancelled, _ := call("POST", authorize+"/start", token, nil, 200)
			ccBegin, _ := url.Parse(completedThenCancelled["url"].(string))
			ccRedirect := visit("GET", ccBegin.RequestURI(), "", nil)
			ccCookie := ccRedirect.Result().Cookies()[0]
			ccDest, _ := ccRedirect.Result().Location()
			ccCallback := authorize + "/callback?code=example&state=" + ccDest.Query().Get("state")
			if tc.p == drive.FN {
				ccCallback = authorize + "/callback?nonce=cc-nonce"
			}
			if rec := visit("GET", ccCallback, "", ccCookie); rec.Code != 200 {
				t.Fatalf("cc callback: %d %s", rec.Code, rec.Body)
			}
			ccPollPath := "/api/v1/drive/logins/" + completedThenCancelled["id"].(string)
			call("DELETE", ccPollPath, token, nil, 200)
			var wipedResult string
			if err := store.DB().QueryRow("SELECT result FROM drive_logins WHERE id=?", completedThenCancelled["id"].(string)).Scan(&wipedResult); err != nil || wipedResult != "" {
				t.Fatalf("expected wiped result after cancel, got %q err=%v", wipedResult, err)
			}
			ccPoll, _ := call("GET", ccPollPath, token, nil, 200)
			if ccPoll["status"] != "denied" {
				t.Fatalf("expected denied status after cancelling complete flow, got %v", ccPoll)
			}
		})
	}
}
