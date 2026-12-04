package drive

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

const (
	FN    = "quark-fn"
	One   = "onedrive-personal"
	Ali   = "aliyun"
	Baidu = "baidu"
	P115  = "115"
	P123  = "123"
)

var Providers = []string{FN, P115, P123, One, Ali, Baidu}

type App struct {
	ClientID string `json:"client_id"`
	Secret   string `json:"secret,omitempty"`
	FNApp    string `json:"fn_app,omitempty"`
	Origin   string `json:"origin"`
}

func (a App) Callback(provider string) string {
	return strings.TrimRight(a.Origin, "/") + "/api/v1/drive/oauth/" + provider + "/callback"
}

// DefaultFNApp is the public FN OAuth gateway identifier used by OpenList-APIPages.
const DefaultFNApp = "com.trim.cloudstorage"

type Grant struct {
	FNClientID string
	FNSignKey  string
	Access     string
	Refresh    string
	Expires    int64
	Space      string
}
type Object map[string]any

func obj(v any) Object { m, _ := v.(map[string]any); return m }
func str(v any) string {
	switch s := v.(type) {
	case string:
		return s
	case json.Number:
		return string(s)
	}
	return ""
}
func number(v any) int64             { i, _ := strconv.ParseInt(str(v), 10, 64); return i }
func (o Object) get(k string) string { return str(o[k]) }
func (o Object) data() Object        { return obj(o["data"]) }

var ErrSigningConfig = errors.New("请管理员在后台为夸克 FN 配置与本次授权匹配的 AppID 和 SignKey，再重新授权")
var ErrExpired = errors.New("网盘授权已失效")
var ErrRate = errors.New("网盘请求受限，请稍后重试")
var ErrUpstream = errors.New("网盘未能完成请求")

type Client struct{ HTTP *http.Client }

func NewClient() Client {
	return Client{HTTP: &http.Client{Timeout: 20 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}}
}
func query(raw string, q url.Values) string {
	if len(q) == 0 {
		return raw
	}
	return raw + "?" + q.Encode()
}
func secure(raw string) bool {
	u, e := url.Parse(raw)
	return e == nil && u.Scheme == "https" && u.Hostname() != "" && u.User == nil
}
func (c Client) request(ctx context.Context, method, endpoint string, headers map[string]string, payload any) (Object, error) {
	var reader io.Reader
	content := ""
	switch v := payload.(type) {
	case nil:
	case url.Values:
		reader = strings.NewReader(v.Encode())
		content = "application/x-www-form-urlencoded"
	default:
		b, e := json.Marshal(v)
		if e != nil {
			return nil, e
		}
		reader = strings.NewReader(string(b))
		content = "application/json"
	}
	req, e := http.NewRequestWithContext(ctx, method, endpoint, reader)
	if e != nil {
		return nil, ErrUpstream
	}
	if content != "" {
		req.Header.Set("Content-Type", content)
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	resp, e := c.HTTP.Do(req)
	if e != nil {
		return nil, ErrUpstream
	}
	defer resp.Body.Close()
	if resp.StatusCode == 401 {
		return nil, ErrExpired
	}
	if resp.StatusCode == 429 {
		return nil, ErrRate
	}
	dec := json.NewDecoder(io.LimitReader(resp.Body, 20<<20))
	dec.UseNumber()
	var o Object
	if e = dec.Decode(&o); e != nil || o == nil {
		return nil, ErrUpstream
	}
	code, errno := o.get("code"), o.get("errno")
	switch o.get("error") {
	case "invalid_grant", "invalid_token":
		return nil, ErrExpired
	}
	switch errno {
	case "-6", "111", "11001":
		return nil, ErrExpired
	case "14001":
		if strings.Contains(o.get("error_info"), "access_token") {
			return nil, ErrExpired
		}
	}
	switch o.get("error_code") {
	case "110", "111":
		return nil, ErrExpired
	}
	switch code {
	case "AccessTokenInvalid", "AccessTokenExpired", "401":
		return nil, ErrExpired
	case "429":
		return nil, ErrRate
	}
	// The 115 Open API reports authentication failures in successful HTTP responses.
	if o["state"] == false && (code == "99" || strings.HasPrefix(code, "401")) {
		return nil, ErrExpired
	}
	apiFailure := code != "" && code != "0" && code != "200"
	vendorFailure := errno != "" && errno != "0" || number(o["error_code"]) != 0 || number(o["status"]) < 0
	if resp.StatusCode/100 != 2 || apiFailure || vendorFailure || o["state"] == false || (o["error"] != nil && o["error"] != "") {
		return nil, ErrUpstream
	}
	return o, nil
}

type endpoints struct{ authorize, token, refresh, scope string }

var oauth = map[string]endpoints{
	One:   {"https://login.microsoftonline.com/consumers/oauth2/v2.0/authorize", "https://login.microsoftonline.com/consumers/oauth2/v2.0/token", "", "offline_access Files.Read"},
	Ali:   {"https://openapi.aliyundrive.com/oauth/authorize", "https://openapi.aliyundrive.com/oauth/access_token", "", "user:base,file:all:read"},
	Baidu: {"https://openapi.baidu.com/oauth/2.0/authorize", "https://openapi.baidu.com/oauth/2.0/token", "", "basic,netdisk"},
	P115:  {"https://passportapi.115.com/open/authorize", "https://passportapi.115.com/open/authCodeToToken", "https://passportapi.115.com/open/refreshToken", ""},
	P123:  {"https://yun.123pan.com/auth", "https://open-api.123pan.com/api/v1/oauth2/access_token", "", "user:base,file:all:read"},
}

const fnOAuth = "https://oauth.fnnas.com/api/v1/oauth/"

func (c Client) Authorize(ctx context.Context, p string, a App, state, verifier string) (string, string, error) {
	if p == FN {
		o, e := c.request(ctx, "POST", fnOAuth+"getAuthUrl", nil, Object{"authType": 4, "grantType": "authorization_code", "redirectUrlToFrontend": a.Callback(p), "trimAppId": a.FNApp})
		if e != nil {
			return "", "", e
		}
		link := o.data().get("authUrlWithNonce")
		u, e := url.Parse(link)
		if e != nil || !secure(link) || u.Hostname() != "pan.quark.cn" {
			return "", "", ErrUpstream
		}
		nonce := o.data().get("nonce")
		if nonce == "" {
			_, nonce, _ = strings.Cut(u.Query().Get("state"), "--trimNonce__")
		}
		if nonce == "" {
			return "", "", ErrUpstream
		}
		return link, nonce, nil
	}
	ep, ok := oauth[p]
	if !ok {
		return "", "", ErrUpstream
	}
	q := url.Values{"client_id": {a.ClientID}, "response_type": {"code"}, "state": {state}, "redirect_uri": {a.Callback(p)}}
	if ep.scope != "" {
		q.Set("scope", ep.scope)
	}
	if p == One {
		sum := sha256.Sum256([]byte(verifier))
		q.Set("code_challenge", base64.RawURLEncoding.EncodeToString(sum[:]))
		q.Set("code_challenge_method", "S256")
	}
	return query(ep.authorize, q), "", nil
}
func (c Client) Exchange(ctx context.Context, p string, a App, code, verifier string, old Grant) (Grant, error) {
	refreshing := old.Refresh != ""
	var o Object
	var e error
	result := old
	if p == FN {
		body := Object{"authType": 4, "trimAppId": a.FNApp}
		action := "exchangeToken"
		if refreshing {
			action = "refreshToken"
			body["refreshToken"] = old.Refresh
		} else {
			body["nonce"] = code
		}
		o, e = c.request(ctx, "POST", fnOAuth+action, nil, body)
		if e != nil {
			return Grant{}, e
		}
		o = o.data()
		if refreshing {
			o = obj(o["tokenInfo"])
		}
		if o == nil {
			return Grant{}, ErrUpstream
		}
		if id, key := o.get("appId"), o.get("signKey"); id != "" && key != "" {
			result.FNClientID = id
			result.FNSignKey = key
		}
		o["access_token"] = o["accessToken"]
		o["refresh_token"] = o["refreshToken"]
		o["expires_in"] = o["expiresIn"]
	} else {
		ep, ok := oauth[p]
		if !ok {
			return Grant{}, ErrUpstream
		}
		u := ep.token
		q := url.Values{"client_id": {a.ClientID}, "client_secret": {a.Secret}, "redirect_uri": {a.Callback(p)}}
		if refreshing {
			q.Set("grant_type", "refresh_token")
			q.Set("refresh_token", old.Refresh)
			if ep.refresh != "" {
				u = ep.refresh
			}
			if p == P115 {
				q = url.Values{"refresh_token": {old.Refresh}}
			}
		} else {
			q.Set("grant_type", "authorization_code")
			q.Set("code", code)
			if p == One {
				q.Set("code_verifier", verifier)
			}
		}
		switch p {
		case Ali:
			body := Object{}
			for k := range q {
				body[k] = q.Get(k)
			}
			o, e = c.request(ctx, "POST", u, nil, body)
		case P123:
			o, e = c.request(ctx, "POST", query(u, q), nil, nil)
		default:
			o, e = c.request(ctx, "POST", u, nil, q)
		}
		if e != nil {
			return Grant{}, e
		}
		if p == P115 {
			o = o.data()
		}
	}
	if o.get("access_token") == "" {
		return Grant{}, ErrUpstream
	}
	refresh := o.get("refresh_token")
	if refresh == "" {
		refresh = old.Refresh
	}
	if refresh == "" {
		return Grant{}, fmt.Errorf("网盘未签发可续期授权")
	}
	expires := int64(0)
	if life := number(o["expires_in"]); life > 0 {
		expires = time.Now().Unix() + life
	}
	result.Access = o.get("access_token")
	result.Refresh = refresh
	result.Expires = expires
	return result, nil
}
