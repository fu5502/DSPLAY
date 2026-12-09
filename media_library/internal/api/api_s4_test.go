package api

import (
	"net/http"
	"testing"
	"io.github.fu5502/media_library/internal/db"
)

func TestMetadataLimitPerAccount(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	a, _, _ := mustRegisterAndLoginDevice(t, srv, "quota_a", db.DeviceClassDesktop, "", true)
	b, _, _ := mustRegisterAndLoginDevice(t, srv, "quota_b", db.DeviceClassDesktop, "", true)
	for i := 0; i <= accountMetaRateLimitPerMin; i++ {
		resp := doJSONReq(srv, http.MethodGet, "/api/v1/metadata/search", a, "", nil, nil)
		if (resp.Code == 429) != (i == accountMetaRateLimitPerMin) {
			t.Fatal(i, resp.Code)
		}
	}
	if resp := doJSONReq(srv, http.MethodGet, "/api/v1/metadata/search", b, "", nil, nil); resp.Code == 429 {
		t.Fatal("rate limit leaked across accounts")
	}
}
