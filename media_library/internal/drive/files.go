package drive

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
)

const graph = "https://graph.microsoft.com/v1.0/me/drive"
const aliAPI = "https://openapi.alipan.com"
const baiduAPI = "https://pan.baidu.com/rest/2.0"
const quarkAPI = "https://open-api-drive.quark.cn"
const pan115 = "https://proapi.115.com/open"
const pan123 = "https://open-api.123pan.com/api"
const driveUA = "DSplay/1.0"

type Remote struct {
	Client
	Provider string
	App      App
	Grant    Grant
}

// FNKeys returns the Quark FN client ID and signing key used for request signing.
func (d Remote) FNKeys() (string, string) {
	if d.App.ClientID != "" && d.App.Secret != "" {
		return d.App.ClientID, d.App.Secret
	}
	return d.Grant.FNClientID, d.Grant.FNSignKey
}

func (d Remote) api(ctx context.Context, method, endpoint string, q url.Values, body any) (Object, error) {
	h := map[string]string{"Authorization": "Bearer " + d.Grant.Access}
	if q == nil {
		q = url.Values{}
	}
	switch d.Provider {
	case Baidu:
		delete(h, "Authorization")
		q.Set("access_token", d.Grant.Access)
	case P123:
		h["Platform"] = "open_platform"
	case P115:
		h["User-Agent"] = driveUA
	case FN:
		clientID, signKey := d.FNKeys()
		if clientID == "" || signKey == "" {
			return nil, ErrSigningConfig
		}
		delete(h, "Authorization")
		u, _ := url.Parse(endpoint)
		ts := strconv.FormatInt(time.Now().UnixMilli(), 10)
		sig := sha256.Sum256([]byte(strings.Join([]string{method, u.Path, ts, signKey}, "&")))
		h["x-pan-tm"] = ts
		h["x-pan-token"] = hex.EncodeToString(sig[:])
		h["x-pan-client-id"] = clientID
		q.Set("req_id", uuid.NewString())
		q.Set("access_token", d.Grant.Access)
	}
	return d.request(ctx, method, query(endpoint, q), h, body)
}

func (d Remote) Identity(ctx context.Context) (subject, label, space string, err error) {
	var o Object
	switch d.Provider {
	case One:
		o, err = d.api(ctx, "GET", graph, nil, nil)
		subject = o.get("id")
		label = obj(obj(o["owner"])["user"]).get("displayName")
	case Ali:
		o, err = d.api(ctx, "POST", aliAPI+"/adrive/v1.0/user/getDriveInfo", nil, Object{})
		subject = o.get("user_id")
		label = o.get("name")
		space = o.get("default_drive_id")
		if space == "" && err == nil {
			err = ErrUpstream
		}
	case Baidu:
		o, err = d.api(ctx, "GET", baiduAPI+"/xpan/nas", url.Values{"method": {"uinfo"}}, nil)
		subject = o.get("uk")
		label = o.get("netdisk_name")
	case P115:
		o, err = d.api(ctx, "GET", pan115+"/user/info", nil, nil)
		subject = o.data().get("user_id")
		label = o.data().get("user_name")
	case P123:
		o, err = d.api(ctx, "GET", pan123+"/v1/user/info", nil, nil)
		subject = o.data().get("uid")
		label = o.data().get("nickname")
	case FN:
		o, err = d.api(ctx, "GET", quarkAPI+"/open/v1/user/info", nil, nil)
		subject = o.data().get("user_id")
		label = o.data().get("nickname")
	}
	if subject == "" && err == nil {
		err = ErrUpstream
	}
	if label == "" {
		label = subject
	}
	return
}
