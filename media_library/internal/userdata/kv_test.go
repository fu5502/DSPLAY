package userdata

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"

	"io.github.fu5502/media_library/internal/account"
	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/events"
	"io.github.fu5502/media_library/internal/vault"
)

func openUserdataTestService(t *testing.T) (*db.Store, *events.Hub, *Service) {
	t.Helper()
	dir := t.TempDir()
	v, err := vault.Open(dir, "")
	if err != nil {
		t.Fatal(err)
	}
	store, err := db.Open(dir, v)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })

	now := store.NowMs()
	_, _ = store.DB().Exec(`INSERT INTO accounts(id, username, password_salt, password_hash, created_at, updated_at) VALUES ('acc1', 'u1', 's', 'h', ?, ?), ('acc2', 'u2', 's', 'h', ?, ?)`, now, now, now, now)

	hub := events.NewHub()
	svc := NewService(store, hub)
	return store, hub, svc
}

func TestAccountKVValidationAndNotifications(t *testing.T) {
	_, hub, svc := openUserdataTestService(t)
	a := &account.Principal{AccountID: "acc1"}
	b := &account.Principal{AccountID: "acc2"}
	ca, unsub := hub.SubscribeAccount(a.AccountID)
	defer unsub()
	cb, unsubB := hub.SubscribeAccount(b.AccountID)
	defer unsubB()
	req := UpsertKVRequest{Value: json.RawMessage("{\"speed\":1.5}")}
	for _, scope := range []string{"device", "unknown", ""} {
		if _, err := svc.UpsertKV(a, scope, "work.speed", "title", req); !errors.Is(err, ErrInvalidInput) {
			t.Fatal(scope, err)
		}
	}
	for _, bad := range []UpsertKVRequest{{Value: json.RawMessage("{")}, {Value: json.RawMessage(strings.Repeat("x", MaxKVValueBytes+1))}} {
		if _, err := svc.UpsertKV(a, KVScopeAccount, "work.speed", "title", bad); !errors.Is(err, ErrInvalidInput) {
			t.Fatal(err)
		}
	}
	if _, err := svc.UpsertKV(a, KVScopeAccount, "work.speed", "title", req); err != nil {
		t.Fatal(err)
	}
	select {
	case <-ca:
	default:
		t.Fatal("missing account event")
	}
	select {
	case <-cb:
		t.Fatal("cross-account event")
	default:
	}
	if list, err := svc.ListKV(b, "", 0, true); err != nil || len(list) != 0 {
		t.Fatal(list, err)
	}
	if err := svc.DeleteKV(a, KVScopeAccount, "work.speed", "title"); err != nil {
		t.Fatal(err)
	}
	if err := svc.DeleteKV(a, KVScopeAccount, "work.speed", "title"); err != nil {
		t.Fatal(err)
	}
}
