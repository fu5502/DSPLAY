package account

import (
	"errors"
	"testing"
	"time"

	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/keyring"
	"io.github.fu5502/media_library/internal/security"
	"io.github.fu5502/media_library/internal/vault"
)

func openTestAccountSvc(t *testing.T) (*Service, *db.Store, func(time.Duration)) {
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

	svc := NewService(store, security.NewLoginLimiter())
	now := time.Unix(1700000000, 0)
	svc.SetClock(func() time.Time { return now })
	return svc, store, func(d time.Duration) { now = now.Add(d) }
}

func makeWrapInput(wrapType, wrapped string) KeyWrapInput {
	return KeyWrapInput{
		WrapType:      wrapType,
		KdfAlg:        keyring.KdfAlgPBKDF2,
		KdfSalt:       "c2FsdF8xMjM0",
		KdfParamsJSON: `{"iterations":600000}`,
		WrappedHK:     wrapped,
		KeyEpoch:      1,
	}
}

func TestRegistrationModesAndRateLimit(t *testing.T) {
	svc, store, advance := openTestAccountSvc(t)

	// 1. Closed registration
	closed := db.RegistrationModeClosed
	if _, err := store.UpdateServerSettings(db.ServerSettingsUpdate{RegistrationMode: &closed}); err != nil {
		t.Fatal(err)
	}
	_, err := svc.Register(RegisterRequest{
		Username: "alice",
		Password: "Password123!",
		Device:   DeviceInput{Class: db.DeviceClassDesktop, Platform: "windows", Name: "PC"},
	}, "10.0.0.1")
	if !errors.Is(err, ErrRegistrationClosed) {
		t.Fatalf("expected ErrRegistrationClosed, got %v", err)
	}

	// 2. Invite-only registration
	invite := db.RegistrationModeInvite
	if _, err := store.UpdateServerSettings(db.ServerSettingsUpdate{RegistrationMode: &invite}); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Register(RegisterRequest{
		Username:   "alice",
		Password:   "Password123!",
		InviteCode: "BADCODE",
		Device:     DeviceInput{Class: db.DeviceClassDesktop},
	}, "10.0.0.2"); !errors.Is(err, ErrInvalidInvite) {
		t.Fatalf("expected ErrInvalidInvite, got %v", err)
	}

	// Seed a single-use invite code.
	if _, err := store.DB().Exec(`
		INSERT INTO invite_codes(code, created_by, max_uses, used_count, revoked, created_at)
		VALUES ('INVITE123', 'admin1', 1, 0, 0, 1700000000000)`,
	); err != nil {
		t.Fatal(err)
	}
	res, err := svc.Register(RegisterRequest{
		Username:   "alice",
		Password:   "Password123!",
		InviteCode: "invite123", // case-insensitive check
		Device:     DeviceInput{Class: db.DeviceClassDesktop, Platform: "windows", Name: "WorkPC"},
	}, "10.0.0.2")
	if err != nil {
		t.Fatalf("invite registration failed: %v", err)
	}
	if res.AccessToken == "" || res.Principal == nil || res.Principal.AccountID == "" || res.Principal.DeviceID == "" {
		t.Fatalf("unexpected auth result: %+v", res)
	}

	// Reusing single-use invite fails.
	if _, err := svc.Register(RegisterRequest{
		Username:   "bob",
		Password:   "Password123!",
		InviteCode: "INVITE123",
		Device:     DeviceInput{Class: db.DeviceClassDesktop},
	}, "10.0.0.3"); !errors.Is(err, ErrInvalidInvite) {
		t.Fatalf("expected ErrInvalidInvite on exhausted code, got %v", err)
	}

	// 3. Open registration + per-IP rate limit (5/hour)
	openMode := db.RegistrationModeOpen
	if _, err := store.UpdateServerSettings(db.ServerSettingsUpdate{RegistrationMode: &openMode}); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 5; i++ {
		u := "user_" + string(rune('a'+i))
		if _, err := svc.Register(RegisterRequest{
			Username: u,
			Password: "Password123!",
			Device:   DeviceInput{Class: db.DeviceClassPhone},
		}, "10.0.0.99"); err != nil {
			t.Fatalf("open registration #%d failed: %v", i, err)
		}
	}
	if _, err := svc.Register(RegisterRequest{
		Username: "user_sixth",
		Password: "Password123!",
		Device:   DeviceInput{Class: db.DeviceClassPhone},
	}, "10.0.0.99"); !errors.Is(err, ErrRateLimited) {
		t.Fatalf("expected ErrRateLimited on 6th registration, got %v", err)
	}
	advance(time.Hour + time.Minute)
	if _, err := svc.Register(RegisterRequest{
		Username: "user_after_window",
		Password: "Password123!",
		Device:   DeviceInput{Class: db.DeviceClassPhone},
	}, "10.0.0.99"); err != nil {
		t.Fatalf("expected registration after rate window to succeed: %v", err)
	}
}

func TestPasswordChangeRecoveryAndSelfDelete(t *testing.T) {
	svc, _, _ := openTestAccountSvc(t)

	reg1, err := svc.Register(RegisterRequest{
		Username:     "rec_user",
		Password:     "OldPass123!",
		RecoveryCode: "RECOV-CODE-8888",
		Device:       DeviceInput{Class: db.DeviceClassDesktop},
		KeyWraps: []KeyWrapInput{
			makeWrapInput(keyring.WrapAccountPassword, "wrapped_old"),
			makeWrapInput(keyring.WrapRecoveryCode, "wrapped_rec"),
		},
	}, "10.3.0.1")
	if err != nil {
		t.Fatal(err)
	}
	// Second session so we can confirm ChangeAccountPassword revokes other sessions.
	reg2, err := svc.Login(LoginRequest{
		Username: "rec_user",
		Password: "OldPass123!",
		Device:   DeviceInput{Class: db.DeviceClassPhone},
	}, "10.3.0.1")
	if err != nil {
		t.Fatal(err)
	}

	newAccWrap := makeWrapInput(keyring.WrapAccountPassword, "wrapped_changed")
	if err := svc.ChangeAccountPassword(reg1.Principal, ChangePasswordRequest{
		OldPassword:    "OldPass123!",
		NewPassword:    "ChangedPass123!",
		NewAccountWrap: &newAccWrap,
	}, "10.3.0.1"); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Authenticate(reg1.AccessToken); err != nil {
		t.Fatalf("current session should stay valid: %v", err)
	}
	if _, err := svc.Authenticate(reg2.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("other session should be revoked, got %v", err)
	}

	// Recovery wrap lookup verifies recovery code first.
	if _, err := svc.GetRecoveryWrap("rec_user", "WRONG-CODE", "10.3.0.2"); !errors.Is(err, ErrInvalidCredentials) {
		t.Fatalf("expected ErrInvalidCredentials for wrong recovery code, got %v", err)
	}
	recWrap, err := svc.GetRecoveryWrap("rec_user", "RECOV-CODE-8888", "10.3.0.2")
	if err != nil || recWrap.WrappedHK != "wrapped_rec" {
		t.Fatalf("unexpected recovery wrap: %+v err=%v", recWrap, err)
	}

	recoveredWrap := makeWrapInput(keyring.WrapAccountPassword, "wrapped_recovered")
	if err := svc.RecoverAccountPassword(RecoverPasswordRequest{
		Username:       "rec_user",
		RecoveryCode:   "RECOV-CODE-8888",
		NewPassword:    "RecoveredPass123!",
		NewAccountWrap: &recoveredWrap,
	}, "10.3.0.2"); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Authenticate(reg1.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("all sessions must be revoked on recovery, got %v", err)
	}
	loggedIn, err := svc.Login(LoginRequest{
		Username: "rec_user",
		Password: "RecoveredPass123!",
		Device:   DeviceInput{Class: db.DeviceClassDesktop},
	}, "10.3.0.2")
	if err != nil {
		t.Fatal(err)
	}
	wraps, err := svc.ListMyKeyWraps(loggedIn.Principal)
	if err != nil {
		t.Fatal(err)
	}
	foundUpdated := false
	for _, w := range wraps {
		if w.WrapType == keyring.WrapAccountPassword && w.WrappedHK == "wrapped_recovered" {
			foundUpdated = true
		}
	}
	if !foundUpdated {
		t.Fatalf("expected updated account wrap after recovery, got %+v", wraps)
	}

	delAfter, err := svc.ScheduleSelfDelete(loggedIn.Principal, "RecoveredPass123!", "10.3.0.2")
	if err != nil || delAfter <= time.Unix(1700000000, 0).UnixMilli() {
		t.Fatalf("unexpected ScheduleSelfDelete result: delAfter=%d err=%v", delAfter, err)
	}
	if _, err := svc.Authenticate(loggedIn.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expected deleted session unauthorized, got %v", err)
	}
	if _, err := svc.Login(LoginRequest{
		Username: "rec_user",
		Password: "RecoveredPass123!",
		Device:   DeviceInput{Class: db.DeviceClassDesktop},
	}, "10.3.0.2"); !errors.Is(err, ErrAccountPendingDelete) {
		t.Fatalf("expected ErrAccountPendingDelete on login, got %v", err)
	}
}

func TestQrScanOwnershipWebKeyIsolationAndExpiry(t *testing.T) {
	svc, _, advance := openTestAccountSvc(t)
	phone, err := svc.Register(RegisterRequest{Username: "qr_test", Password: "Password123!",
		Device: DeviceInput{Class: db.DeviceClassPhone, Name: "Phone"}}, "127.0.0.1")
	if err != nil {
		t.Fatal(err)
	}
	ticket, err := svc.CreateQrSession(CreateQrRequest{DeviceClass: db.DeviceClassWeb, EphemeralPubkey: "challenge"}, "127.0.0.1")
	if err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ {
		if err := svc.ScanQrSession(phone.Principal, ticket.QrID, "challenge"); err != nil {
			t.Fatal(err)
		}
	}
	other := &Principal{AccountID: "different-account"}
	if err := svc.ScanQrSession(other, ticket.QrID, "challenge"); !errors.Is(err, ErrConflict) {
		t.Fatalf("second scanner: %v", err)
	}
	if err := svc.ConfirmQrSession(other, ticket.QrID, ConfirmQrRequest{}, ""); !errors.Is(err, ErrConflict) {
		t.Fatalf("different confirmer: %v", err)
	}
	if err := svc.ConfirmQrSession(phone.Principal, ticket.QrID, ConfirmQrRequest{EncryptedHK: "native-key"}, ""); !errors.Is(err, ErrConflict) {
		t.Fatalf("web key rejection: %v", err)
	}
	if err := svc.DeclineQrSession(other, ticket.QrID); err != nil {
		t.Fatal(err)
	}
	state, err := svc.PollQrSession(ticket.QrID, ticket.PollSecret, "")
	if err != nil || state.Status != "scanned" {
		t.Fatalf("scan state: %v", err)
	}
	advance(QrSessionTTL)
	if err := svc.ConfirmQrSession(phone.Principal, ticket.QrID, ConfirmQrRequest{}, ""); !errors.Is(err, ErrConflict) {
		t.Fatalf("late confirm: %v", err)
	}
	state, err = svc.PollQrSession(ticket.QrID, ticket.PollSecret, "")
	if err != nil || state.Status != "expired" || state.AccessToken != "" {
		t.Fatalf("expired state: %v", err)
	}
}

func TestQrLoginE2EEHandshakeAndDeviceSessionRevoke(t *testing.T) {
	svc, _, _ := openTestAccountSvc(t)

	phone, err := svc.Register(RegisterRequest{
		Username: "qr_owner",
		Password: "Password123!",
		Device:   DeviceInput{Class: db.DeviceClassPhone, Platform: "ios", Name: "Phone"},
	}, "10.4.0.1")
	if err != nil {
		t.Fatal(err)
	}
	qr, err := svc.CreateQrSession(CreateQrRequest{
		DeviceClass:     db.DeviceClassTV,
		Platform:        "androidtv",
		DeviceName:      "Sony TV",
		EphemeralPubkey: "x25519_pub_base64",
	}, "10.4.0.2")
	if err != nil {
		t.Fatal(err)
	}

	if _, err := svc.PollQrSession(qr.QrID, "qrs_wrong_secret", "10.4.0.2"); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expected wrong poll_secret ErrUnauthorized, got %v", err)
	}
	pending, err := svc.PollQrSession(qr.QrID, qr.PollSecret, "10.4.0.2")
	if err != nil || pending.Status != "pending" {
		t.Fatalf("expected pending poll, got %+v err=%v", pending, err)
	}

	info, err := svc.GetQrSessionInfo(qr.QrID)
	if err != nil || info.EphemeralPubkey != "x25519_pub_base64" {
		t.Fatalf("unexpected GetQrSessionInfo: %+v err=%v", info, err)
	}

	if err := svc.ConfirmQrSession(phone.Principal, qr.QrID, ConfirmQrRequest{
		EncryptedHK: "cipher_hk_for_tv",
	}, "10.4.0.1"); err != nil {
		t.Fatalf("ConfirmQrSession failed: %v", err)
	}
	if err := svc.ConfirmQrSession(phone.Principal, qr.QrID, ConfirmQrRequest{
		EncryptedHK: "cipher_hk_for_tv",
	}, "10.4.0.1"); !errors.Is(err, ErrConflict) {
		t.Fatalf("expected second ConfirmQrSession ErrConflict, got %v", err)
	}

	polled, err := svc.PollQrSession(qr.QrID, qr.PollSecret, "10.4.0.2")
	if err != nil || polled.Status != "confirmed" || polled.AccessToken == "" || polled.EncryptedHK != "cipher_hk_for_tv" {
		t.Fatalf("unexpected confirmed poll: %+v err=%v", polled, err)
	}
	// Single-consume invariant: second poll must fail.
	if _, err := svc.PollQrSession(qr.QrID, qr.PollSecret, "10.4.0.2"); !errors.Is(err, ErrConflict) {
		t.Fatalf("expected replay poll ErrConflict, got %v", err)
	}

	tvPrincipal, err := svc.Authenticate(polled.AccessToken)
	if err != nil || tvPrincipal.DeviceClass != db.DeviceClassTV {
		t.Fatalf("expected valid TV principal, got %+v err=%v", tvPrincipal, err)
	}

	devices, err := svc.ListDevices(phone.Principal)
	if err != nil || len(devices) != 2 {
		t.Fatalf("expected 2 devices, got %d err=%v", len(devices), err)
	}
	sessions, err := svc.ListSessions(phone.Principal)
	if err != nil || len(sessions) != 2 {
		t.Fatalf("expected 2 sessions, got %d err=%v", len(sessions), err)
	}

	if err := svc.RevokeDevice(phone.Principal, tvPrincipal.DeviceID, "10.4.0.1"); err != nil {
		t.Fatalf("RevokeDevice failed: %v", err)
	}
	if _, err := svc.Authenticate(polled.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expected revoked TV token unauthorized, got %v", err)
	}
}
