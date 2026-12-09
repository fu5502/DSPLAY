package api

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"io.github.fu5502/media_library/internal/account"
	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/userdata"
)

func TestAccountOverviewAndDeviceSyncLifecycle(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	tokA, accA, devA := mustRegisterAndLoginDevice(t, srv, "sync_user_a", db.DeviceClassDesktop, "10.0.0.1:1000", true)
	tokB, accBCheck, devB := mustRegisterAndLoginDevice(t, srv, "sync_user_a", db.DeviceClassPhone, "10.0.0.2:1000", false)
	tokW, _, devW := mustRegisterAndLoginDevice(t, srv, "sync_user_a", "web", "10.0.0.3:1000", false)
	if accBCheck != accA {
		t.Fatalf("expected same account, got %s vs %s", accA, accBCheck)
	}
	tokOther, _, _ := mustRegisterAndLoginDevice(t, srv, "sync_user_b", db.DeviceClassDesktop, "10.0.0.4:1000", true)

	fetchOverview := func(tok string) account.AccountOverview {
		t.Helper()
		res := doJSONReq(srv, http.MethodGet, "/api/v1/account/overview", tok, "", nil, nil)
		if res.Code != http.StatusOK {
			t.Fatalf("overview status=%d body=%s", res.Code, res.Body.String())
		}
		var body struct {
			Code     int                     `json:"code"`
			Overview account.AccountOverview `json:"overview"`
		}
		if err := json.Unmarshal(res.Body.Bytes(), &body); err != nil {
			t.Fatalf("decode overview: %v (%s)", err, res.Body.String())
		}
		return body.Overview
	}

	// 1. Initial empty overview & account isolation
	initOv := fetchOverview(tokW)
	if initOv.Library.MediaCount != 0 || initOv.Library.FileCount != 0 || initOv.PersonalState.WatchProgressTotal != 0 {
		t.Fatalf("expected empty initial overview, got %+v", initOv)
	}
	if initOv.Sync.DevicesTotal != 3 || initOv.Sync.DevicesClientTotal != 2 || initOv.Sync.DevicesNeverSyncedCount != 2 {
		t.Fatalf("unexpected initial device summary: %+v", initOv.Sync)
	}

	// 2. Device A uploads media (source_count=3), mount, iptv, progress (watched + in-progress), favorite, list+entry, kv
	secretMediaCipher := base64.StdEncoding.EncodeToString([]byte("TOP_SECRET_E2EE_MEDIA_PAYLOAD_1234567890"))
	secretMountCipher := base64.StdEncoding.EncodeToString([]byte("TOP_SECRET_E2EE_MOUNT_PAYLOAD_1234567890"))
	secretIptvCipher := base64.StdEncoding.EncodeToString([]byte("TOP_SECRET_E2EE_IPTV_PAYLOAD_1234567890"))
	postLib := doJSONReq(srv, http.MethodPost, "/api/v1/account/library", tokA, "", nil, map[string]any{
		"items": []userdata.LibraryRecord{
			{Kind: "media", Key: strings.Repeat("a", 64), Digest: strings.Repeat("1", 64), SourceCount: 3, Ciphertext: secretMediaCipher},
			{Kind: "mount", Key: strings.Repeat("b", 64), Digest: strings.Repeat("2", 64), Ciphertext: secretMountCipher},
			{Kind: "iptv", Key: strings.Repeat("c", 64), Digest: strings.Repeat("3", 64), Ciphertext: secretIptvCipher},
		},
	})
	if postLib.Code != http.StatusOK {
		t.Fatalf("post library failed: %d %s", postLib.Code, postLib.Body.String())
	}

	if r := doJSONReq(srv, http.MethodPost, "/api/v1/progress", tokA, "", nil, map[string]any{
		"work_key":    "tmdb:movie:1001",
		"position_ms": 5400000,
		"duration_ms": 5400000,
		"watched":     true,
		"play_count":  1,
	}); r.Code != http.StatusOK {
		t.Fatalf("upsert watched progress failed: %d %s", r.Code, r.Body.String())
	}
	if r := doJSONReq(srv, http.MethodPost, "/api/v1/progress", tokA, "", nil, map[string]any{
		"work_key":       "tmdb:tv:2002",
		"season_number":  1,
		"episode_number": 3,
		"position_ms":    120000,
		"duration_ms":    2400000,
	}); r.Code != http.StatusOK {
		t.Fatalf("upsert in-progress failed: %d %s", r.Code, r.Body.String())
	}
	if r := doJSONReq(srv, http.MethodPut, "/api/v1/favorites/tmdb%3Amovie%3A1001", tokA, "", nil, nil); r.Code != http.StatusOK {
		t.Fatalf("add favorite failed: %d %s", r.Code, r.Body.String())
	}
	createList := doJSONReq(srv, http.MethodPost, "/api/v1/lists", tokA, "", nil, map[string]any{
		"kind":  "custom",
		"title": "My Custom List",
	})
	if createList.Code != http.StatusOK {
		t.Fatalf("create list failed: %d %s", createList.Code, createList.Body.String())
	}
	var createdListResp struct {
		List struct {
			ID string `json:"id"`
		} `json:"list"`
	}
	if err := json.Unmarshal(createList.Body.Bytes(), &createdListResp); err != nil || createdListResp.List.ID == "" {
		t.Fatalf("decode created list: %v %s", err, createList.Body.String())
	}
	if r := doJSONReq(srv, http.MethodPost, "/api/v1/lists/"+createdListResp.List.ID+"/entries", tokA, "", nil, map[string]any{
		"work_key": "tmdb:movie:1001",
	}); r.Code != http.StatusOK {
		t.Fatalf("add list entry failed: %d %s", r.Code, r.Body.String())
	}
	if r := doJSONReq(srv, http.MethodPut, "/api/v1/kv/account/player/audio_lang", tokA, "", nil, map[string]any{
		"value": map[string]string{"lang": "zh"},
	}); r.Code != http.StatusOK {
		t.Fatalf("upsert kv failed: %d %s", r.Code, r.Body.String())
	}

	// Other account pushes records to advance global AUTOINCREMENT revision between Account A's revisions.
	for i := 0; i < 4; i++ {
		otherRes := doJSONReq(srv, http.MethodPost, "/api/v1/account/library", tokOther, "", nil, map[string]any{
			"items": []userdata.LibraryRecord{
				{Kind: "media", Key: fmt.Sprintf("%064x", i+100), Digest: strings.Repeat("f", 64), SourceCount: 5, Ciphertext: secretMediaCipher},
			},
		})
		if otherRes.Code != http.StatusOK {
			t.Fatalf("other account library push failed: %d %s", otherRes.Code, otherRes.Body.String())
		}
	}

	// 3. Inspect Account A overview via Web portal device W
	ovRes := doJSONReq(srv, http.MethodGet, "/api/v1/account/overview", tokW, "", nil, nil)
	if ovRes.Code != http.StatusOK {
		t.Fatalf("overview status=%d body=%s", ovRes.Code, ovRes.Body.String())
	}
	rawOverview := ovRes.Body.String()
	for _, forbidden := range []string{secretMediaCipher, secretMountCipher, secretIptvCipher, "audio_lang", "My Custom List", "tmdb:movie:1001"} {
		if strings.Contains(rawOverview, forbidden) {
			t.Fatalf("overview leaked private content %q: %s", forbidden, rawOverview)
		}
	}

	ov := fetchOverview(tokW)
	if ov.Library.MediaCount != 1 || ov.Library.FileCount != 3 || ov.Library.MountCount != 1 || ov.Library.IptvCount != 1 {
		t.Fatalf("unexpected library counts: %+v", ov.Library)
	}
	if ov.Library.ActiveRecordsTotal != 3 || ov.Library.StorageBytes <= 0 {
		t.Fatalf("unexpected library totals/bytes: %+v", ov.Library)
	}
	if ov.Library.LastUpdatedAt == nil || ov.Library.LastUpdatedByDeviceID != devA || ov.Library.LastUpdatedByDeviceName == "" {
		t.Fatalf("expected library updated attribution to devA (%s), got %+v", devA, ov.Library)
	}
	if ov.PersonalState.WatchProgressTotal != 2 || ov.PersonalState.WatchedCount != 1 || ov.PersonalState.InProgressCount != 1 {
		t.Fatalf("unexpected progress stats: %+v", ov.PersonalState)
	}
	if ov.PersonalState.FavoritesCount != 1 || ov.PersonalState.ListsTotal != 1 || ov.PersonalState.ListEntriesCount != 1 || ov.PersonalState.KVCount != 1 {
		t.Fatalf("unexpected fav/lists/kv stats: %+v", ov.PersonalState)
	}
	if ov.Sync.LastSyncAt == nil || ov.Sync.DevicesSyncedCount != 1 || ov.Sync.DevicesNeverSyncedCount != 1 || ov.Sync.DevicesBehindCount != 0 {
		t.Fatalf("unexpected sync summary: %+v", ov.Sync)
	}
	if len(ov.RecentActivity) == 0 {
		t.Fatalf("expected recent activity items")
	}

	// Verify /api/v1/account/devices matches per-device expectations
	devRes := doJSONReq(srv, http.MethodGet, "/api/v1/account/devices", tokW, "", nil, nil)
	if devRes.Code != http.StatusOK {
		t.Fatalf("devices status=%d body=%s", devRes.Code, devRes.Body.String())
	}
	var devBody struct {
		Devices []account.DeviceView `json:"devices"`
	}
	if err := json.Unmarshal(devRes.Body.Bytes(), &devBody); err != nil {
		t.Fatalf("decode devices: %v", err)
	}
	byID := map[string]account.DeviceView{}
	for _, d := range devBody.Devices {
		byID[d.ID] = d
	}
	if dA := byID[devA]; dA.SyncStatus != "synced" || dA.PendingLibraryRecords != 0 || dA.PendingStateChanges != 0 || dA.WrittenRecordsCount != 3 || dA.WrittenMediaCount != 1 || dA.LastLibraryPushAt == nil || dA.LastStateSyncAt == nil {
		t.Fatalf("unexpected devA state: %+v", dA)
	}
	if dB := byID[devB]; dB.SyncStatus != "never" || dB.PendingLibraryRecords != 3 || dB.PendingStateChanges != ov.PersonalState.LatestChangeSeq {
		t.Fatalf("unexpected devB state: %+v", dB)
	}
	if dW := byID[devW]; dW.SyncStatus != "web" || dW.LastSyncAt != nil || !dW.IsCurrentDevice {
		t.Fatalf("unexpected web device state (must stay web & never fake sync): %+v", dW)
	}

	// Other account overview remains completely isolated.
	otherOv := fetchOverview(tokOther)
	if otherOv.Library.MediaCount != 4 || otherOv.Library.FileCount != 20 || otherOv.PersonalState.WatchProgressTotal != 0 {
		t.Fatalf("unexpected other account overview: %+v", otherOv)
	}

	// 4. Device B pulls library & personal state (lists with include_entries=true)
	if r := doJSONReq(srv, http.MethodGet, "/api/v1/account/library?after=0", tokB, "", nil, nil); r.Code != http.StatusOK {
		t.Fatalf("devB library pull failed: %d %s", r.Code, r.Body.String())
	}
	if r := doJSONReq(srv, http.MethodGet, "/api/v1/lists?include_entries=true", tokB, "", nil, nil); r.Code != http.StatusOK {
		t.Fatalf("devB lists pull failed: %d %s", r.Code, r.Body.String())
	}

	ovAfterPull := fetchOverview(tokW)
	if ovAfterPull.Sync.DevicesSyncedCount != 2 || ovAfterPull.Sync.DevicesNeverSyncedCount != 0 || ovAfterPull.Sync.DevicesBehindCount != 0 {
		t.Fatalf("expected both client devices synced after devB pull, got %+v", ovAfterPull.Sync)
	}
	for _, d := range ovAfterPull.Devices {
		if d.ID == devB {
			if d.SyncStatus != "synced" || d.PendingLibraryRecords != 0 || d.PendingStateChanges != 0 || d.LastLibraryPullAt == nil || d.LastStateSyncAt == nil {
				t.Fatalf("expected devB synced after pull, got %+v", d)
			}
		}
	}

	// 5. Device A pushes 1 more media record (meanwhile Account B already advanced global revision!)
	// Device B's PendingLibraryRecords must be exactly 1 (never headRev - lastRev across accounts).
	postMore := doJSONReq(srv, http.MethodPost, "/api/v1/account/library", tokA, "", nil, map[string]any{
		"items": []userdata.LibraryRecord{
			{Kind: "media", Key: strings.Repeat("d", 64), Digest: strings.Repeat("4", 64), SourceCount: 2, Ciphertext: secretMediaCipher},
		},
	})
	if postMore.Code != http.StatusOK {
		t.Fatalf("post more library failed: %d %s", postMore.Code, postMore.Body.String())
	}

	ovBehind := fetchOverview(tokW)
	if ovBehind.Library.MediaCount != 2 || ovBehind.Library.FileCount != 5 {
		t.Fatalf("unexpected media/file count after second push: %+v", ovBehind.Library)
	}
	if ovBehind.Sync.DevicesSyncedCount != 1 || ovBehind.Sync.DevicesBehindCount != 1 {
		t.Fatalf("expected 1 synced and 1 behind, got %+v", ovBehind.Sync)
	}
	for _, d := range ovBehind.Devices {
		if d.ID == devB {
			if d.SyncStatus != "behind" || d.PendingLibraryRecords != 1 {
				t.Fatalf("expected devB behind by exactly 1 library record, got %+v", d)
			}
		}
	}
}
