package api

import (
	"encoding/json"
	"net/http"

	"testing"
)

func mustRegisterAndLoginDevice(t *testing.T, srv *Server, username, deviceClass, ip string, register bool) (token, accountID, deviceID string) {
	t.Helper()
	var resBody []byte
	if register {
		r := doJSONReq(srv, http.MethodPost, "/api/v1/auth/register", "", ip, nil, map[string]any{
			"username": username,
			"password": "Password123!",
			"device":   map[string]string{"class": deviceClass, "platform": "testos", "name": username + "-" + deviceClass},
		})
		if r.Code != http.StatusOK {
			t.Fatalf("register %s failed: %d %s", username, r.Code, r.Body.String())
		}
		resBody = r.Body.Bytes()
	} else {
		r := doJSONReq(srv, http.MethodPost, "/api/v1/auth/login", "", ip, nil, map[string]any{
			"username": username,
			"password": "Password123!",
			"device":   map[string]string{"class": deviceClass, "platform": "testos", "name": username + "-" + deviceClass},
		})
		if r.Code != http.StatusOK {
			t.Fatalf("login %s (%s) failed: %d %s", username, deviceClass, r.Code, r.Body.String())
		}
		resBody = r.Body.Bytes()
	}
	var parsed struct {
		AccessToken string `json:"access_token"`
		Principal   struct {
			AccountID string `json:"account_id"`
			DeviceID  string `json:"device_id"`
		} `json:"principal"`
	}
	_ = json.Unmarshal(resBody, &parsed)
	return parsed.AccessToken, parsed.Principal.AccountID, parsed.Principal.DeviceID
}

func mustReadyAdminToken(t *testing.T, srv *Server) string {
	t.Helper()
	l := doJSONReq(srv, http.MethodPost, "/api/admin/auth/login", "", "", nil, map[string]string{
		"username": "admin", "password": "admin",
	})
	if l.Code != http.StatusOK {
		t.Fatalf("admin login failed: %d %s", l.Code, l.Body.String())
	}
	var parsed struct {
		AccessToken string `json:"access_token"`
	}
	_ = json.Unmarshal(l.Body.Bytes(), &parsed)
	c := doJSONReq(srv, http.MethodPost, "/api/admin/auth/change-password", parsed.AccessToken, "", nil, map[string]string{
		"old_password": "admin", "new_password": "AdminStrongPass123!",
	})
	if c.Code != http.StatusOK {
		t.Fatalf("admin change password failed: %d %s", c.Code, c.Body.String())
	}
	return parsed.AccessToken
}
