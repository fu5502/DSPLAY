package api

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
	"ttplay/media_library/internal/account"
	"ttplay/media_library/internal/db"
	"ttplay/media_library/internal/userdata"
)

func TestAccountLibraryIsolationAndRetry(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	a, accountA, _ := mustRegisterAndLoginDevice(t, srv, "private_a", db.DeviceClassDesktop, "10.1.1.1:4000", true)
	b, accountB, _ := mustRegisterAndLoginDevice(t, srv, "private_b", db.DeviceClassDesktop, "10.1.1.2:4000", true)
	path := "/api/v1/account/library"
	item := userdata.LibraryRecord{Kind: "mount", Key: strings.Repeat("a", 64), Digest: strings.Repeat("b", 64), Ciphertext: base64.StdEncoding.EncodeToString(make([]byte, 32))}
	post := func() userdata.LibraryAck {
		res := doJSONReq(srv, http.MethodPost, path, a, "", nil, map[string]any{"items": []userdata.LibraryRecord{item}})
		var out struct{ Acks []userdata.LibraryAck }
		if res.Code != 200 || json.Unmarshal(res.Body.Bytes(), &out) != nil || len(out.Acks) != 1 {
			t.Fatal(res.Code, res.Body.String())
		}
		return out.Acks[0]
	}
	profile := doJSONReq(srv, http.MethodGet, "/api/v1/auth/profile", a, "", nil, nil)
	if profile.Code != 200 || !strings.Contains(profile.Body.String(), accountA) || strings.Contains(profile.Body.String(), accountB) {
		t.Fatal("account profile", profile.Body.String())
	}
	cached := doJSONReq(srv, http.MethodGet, "/api/v1/auth/profile", a, "", map[string]string{"If-None-Match": profile.Header().Get("ETag")}, nil)
	if cached.Code != http.StatusNotModified {
		t.Fatal("account profile cache", cached.Code)
	}
	first := post()
	if !first.Applied || post() != first {
		t.Fatal("retry allocated a revision")
	}
	item.Digest = strings.Repeat("c", 64)
	if r := post(); r.Applied || r.Revision != first.Revision {
		t.Fatal("stale writer replaced source")
	}
	other := doJSONReq(srv, http.MethodGet, path, b, "", nil, nil)
	if other.Code != 200 || !strings.Contains(other.Body.String(), `"items":[]`) {
		t.Fatal(other.Body.String())
	}
	if items, err := srv.UserData.AccountLibraryPage(&account.Principal{AccountID: accountB}, 0); err != nil || len(items) > 0 {
		t.Fatal("account isolation", items, err)
	}
	item.Revision = first.Revision
	item.Deleted = true
	item.Ciphertext = ""
	removed := post()
	rows, err := srv.UserData.AccountLibraryPage(&account.Principal{AccountID: accountA}, first.Revision)
	if err != nil || len(rows) != 1 || !rows[0].Deleted || rows[0].Revision != removed.Revision {
		t.Fatal("delta after deletion", rows, err)
	}
}

func TestMediaRecordsOnlyAcceptUpserts(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	_, accountID, _ := mustRegisterAndLoginDevice(t, srv, "media_upserts", db.DeviceClassDesktop, "10.1.1.5:4000", true)
	p := &account.Principal{AccountID: accountID}
	for _, kind := range []string{"media"} {
		item := userdata.LibraryRecord{Kind: kind, Key: strings.Repeat("1", 64), Digest: strings.Repeat("2", 64), Ciphertext: base64.StdEncoding.EncodeToString(make([]byte, 33))}
		merge := func() userdata.LibraryAck {
			t.Helper()
			acks, err := srv.UserData.MergeAccountLibrary(p, []userdata.LibraryRecord{item})
			if err != nil || len(acks) != 1 || !acks[0].Applied {
				t.Fatal(acks, err)
			}
			return acks[0]
		}
		first := merge()
		if merge() != first {
			t.Fatalf("%s duplicate allocated a revision", kind)
		}
		item.Revision = first.Revision
		item.Deleted = true
		item.Ciphertext = ""
		if _, err := srv.UserData.MergeAccountLibrary(p, []userdata.LibraryRecord{item}); !errors.Is(err, userdata.ErrInvalidInput) {
			t.Fatalf("%s deletion returned %v", kind, err)
		}
		if delta, err := srv.UserData.AccountLibraryPage(p, first.Revision); err != nil || len(delta) != 0 {
			t.Fatal(delta, err)
		}
	}
	rows, err := srv.UserData.AccountLibraryPage(p, 0)
	if err != nil || len(rows) != 1 || rows[0].Deleted {
		t.Fatal(rows, err)
	}
}

func TestMediaDocumentPagesAndConcurrentCursor(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	_, accountID, _ := mustRegisterAndLoginDevice(t, srv, "long_series", db.DeviceClassDesktop, "10.1.1.5:4000", true)
	p := &account.Principal{AccountID: accountID}
	payload := base64.StdEncoding.EncodeToString(make([]byte, 600<<10))
	var records []userdata.LibraryRecord
	for i := 0; i < 4; i++ {
		records = append(records, userdata.LibraryRecord{Kind: "media", Key: fmt.Sprintf("%064x", i),
			Digest: strings.Repeat("b", 64), SourceCount: 1000, Ciphertext: payload})
	}
	acks, err := srv.UserData.MergeAccountLibrary(p, records, 0)
	if err != nil {
		t.Fatal(err)
	}
	// A short page can still have a successor when documents are large.
	page, more, err := srv.UserData.AccountLibraryPageWithLimit(p, 0)
	if err != nil || !more || len(page) != 2 {
		t.Fatalf("first page size=%d more=%v err=%v", len(page), more, err)
	}
	tail, more, err := srv.UserData.AccountLibraryPageWithLimit(p, page[1].Revision)
	if err != nil || more || len(tail) != 2 || tail[1].Revision != acks[3].Revision {
		t.Fatalf("tail size=%d more=%v err=%v", len(tail), more, err)
	}
	records[0].Revision = acks[0].Revision
	records[0].Digest = strings.Repeat("c", 64)
	if _, err := srv.UserData.MergeAccountLibrary(p, records[:1], page[1].Revision); !errors.Is(err, userdata.ErrLibraryAdvanced) {
		t.Fatalf("stale device did not pull intervening writes: %v", err)
	}
	// A reassignment writes the old and new documents together. One incorrect
	// base version must roll back the other document in the same transaction.
	records[1].Digest = strings.Repeat("d", 64)
	if _, err := srv.UserData.MergeAccountLibrary(p, records[:2], acks[3].Revision); !errors.Is(err, userdata.ErrLibraryAdvanced) {
		t.Fatal(err)
	}
	delta, err := srv.UserData.AccountLibraryPage(p, acks[3].Revision)
	if err != nil || len(delta) != 0 {
		t.Fatalf("partial conflict commit: %d records, %v", len(delta), err)
	}
}

func TestAccountProgressCursorAndConflicts(t *testing.T) {
	srv, _, _ := newTestAPIServer(t, "")
	_, progressAccountID, _ := mustRegisterAndLoginDevice(t, srv, "progress_cursor", db.DeviceClassDesktop, "10.2.1.1:4000", true)
	p := &account.Principal{AccountID: progressAccountID}
	for i := 0; i < 505; i++ {
		if _, err := srv.UserData.UpsertProgress(p, userdata.UpsertProgressRequest{WorkKey: fmt.Sprintf("tmdb:movie:%04d", i), PositionMs: 20000}); err != nil {
			t.Fatal(err)
		}
	}
	page, key, err := srv.UserData.ProgressPage(p, "", 500)
	if err != nil || len(page) != 500 || key == "" {
		t.Fatal(len(page), key, err)
	}
	row := page[0]
	base := row.UpdatedAt
	req := userdata.UpsertProgressRequest{WorkKey: row.WorkKey, PositionMs: 35000, BaseUpdatedAt: &base, MutationID: "view-2"}
	ack, err := srv.UserData.UpsertProgress(p, req)
	if err != nil || ack.PositionMs != 35000 {
		t.Fatal(ack, err)
	}
	repeat, err := srv.UserData.UpsertProgress(p, req)
	if err != nil || repeat.UpdatedAt != ack.UpdatedAt {
		t.Fatal("duplicate", repeat, err)
	}
	zero := int64(0)
	req.BaseUpdatedAt = &zero
	req.MutationID = "guest"
	req.PositionMs = 20000
	imported, err := srv.UserData.UpsertProgress(p, req)
	if err != nil || imported.PositionMs != 35000 {
		t.Fatal("guest replaced progress", imported, err)
	}
	tail, end, err := srv.UserData.ProgressPage(p, key, 500)
	if err != nil || end != "" || len(tail) != 5 || tail[0].ProgressKey <= key {
		t.Fatal(len(tail), end, err)
	}
}
func TestFlutterAccountLibraryRoundTrip(t *testing.T) {
	runFlutterAccountLibrary(t, "test/library_cloud/member_library_round_trip_test.dart")
}

func TestFlutterAccountLibraryScale(t *testing.T) {
	if os.Getenv("TTPLAY_TEST_LIBRARY_SCALE") == "" {
		t.Skip("set TTPLAY_TEST_LIBRARY_SCALE to a comma-separated list of file counts")
	}
	runFlutterAccountLibrary(t, "test/library_cloud/member_library_scale_test.dart")
}

func runFlutterAccountLibrary(t *testing.T, testFile string) {
	t.Helper()
	flutter := os.Getenv("TTPLAY_TEST_FLUTTER")
	if flutter == "" {
		t.Skip("set TTPLAY_TEST_FLUTTER to the Flutter executable for the cross-client integration test")
	}
	srv, _, _ := newTestAPIServer(t, "")
	srv = NewServer(srv.Store, srv.Meta, srv.Scraper, srv.Hub, srv.Plat, srv.Acc)
	srv.Acc.SetClock(time.Now)
	server := httptest.NewServer(srv.Mux)
	defer server.Close()
	cmd := exec.Command(flutter, "test", "--no-pub", "--reporter", "expanded", testFile)
	cmd.Dir = filepath.Join("..", "..", "..")
	cmd.Env = append(os.Environ(), "TTPLAY_TEST_MEMBER_SERVER="+server.URL)
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	if err := cmd.Run(); err != nil {
		t.Fatal(err)
	}
}
