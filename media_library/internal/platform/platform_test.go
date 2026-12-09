package platform

import (
	"errors"


	"strings"
	"testing"
	"time"

	"io.github.fu5502/media_library/internal/db"

	"io.github.fu5502/media_library/internal/security"
	"io.github.fu5502/media_library/internal/vault"
)

func openTestPlatform(t *testing.T, allowedCIDRs string) (*Service, *db.Store, func(time.Duration)) {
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

	svc, err := NewService(store, security.NewLoginLimiter(), allowedCIDRs)
	if err != nil {
		t.Fatal(err)
	}
	now := time.Unix(1700000000, 0)
	svc.SetClock(func() time.Time { return now })
	return svc, store, func(d time.Duration) { now = now.Add(d) }
}

func TestAdminSeedLoginLockoutChangeAndCLIReset(t *testing.T) {
	svc, _, advance := openTestPlatform(t, "127.0.0.1,10.0.0.0/8")

	usingDef, err := svc.EnsureDefaultAdmin("", "")
	if err != nil || !usingDef {
		t.Fatalf("expected default admin flag true, usingDef=%v err=%v", usingDef, err)
	}

	// Disallowed IP rejected
	if _, err := svc.Login("admin", "admin", "203.0.113.9", "ua"); !errors.Is(err, ErrForbiddenIP) {
		t.Fatalf("expected ErrForbiddenIP, got %v", err)
	}

	// Default admin/admin login yields must_change_password=true
	loginRes, err := svc.Login("admin", "admin", "127.0.0.1", "browser")
	if err != nil || !loginRes.Admin.MustChangePassword || !strings.HasPrefix(loginRes.AccessToken, AdminTokenPrefix) {
		t.Fatalf("unexpected default admin login: res=%+v err=%v", loginRes, err)
	}
	// Another login so we verify ChangePassword revokes other sessions
	loginRes2, err := svc.Login("admin", "admin", "10.0.0.5", "browser2")
	if err != nil {
		t.Fatal(err)
	}

	// User token prefix must never authenticate as admin
	if _, err := svc.Authenticate("usr_fake_token"); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expected ErrUnauthorized for user-prefixed token, got %v", err)
	}

	// ChangePassword clears must_change_password and revokes other sessions
	if err := svc.ChangePassword(loginRes.Admin.AdminID, "admin", "", "StrongAdminPass1!", loginRes.TokenID, "127.0.0.1"); err != nil {
		t.Fatalf("ChangePassword: %v", err)
	}
	if p, err := svc.Authenticate(loginRes.AccessToken); err != nil || p.MustChangePassword {
		t.Fatalf("expected kept session valid and flag cleared, p=%+v err=%v", p, err)
	}
	if _, err := svc.Authenticate(loginRes2.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expected other admin session to be revoked, got %v", err)
	}
	if stillDef, _ := svc.EnsureDefaultAdmin("", ""); stillDef {
		t.Fatal("expected usingDefaultPass false after password change")
	}

	// 5 failed logins trigger 15-minute lockout
	for i := 0; i < 5; i++ {
		if _, err := svc.Login("admin", "wrong-pass", "127.0.0.1", "ua"); !errors.Is(err, ErrInvalidCredentials) {
			t.Fatalf("attempt %d err=%v", i, err)
		}
	}
	if _, err := svc.Login("admin", "StrongAdminPass1!", "127.0.0.1", "ua"); !errors.Is(err, ErrRateLimited) {
		t.Fatalf("expected ErrRateLimited during lockout, got %v", err)
	}
	advance(16 * time.Minute)

	// CLI reset revokes remaining sessions and allows login with new password
	if err := svc.ResetAdminPasswordCLI("admin", "CliResetPass9!"); err != nil {
		t.Fatalf("ResetAdminPasswordCLI: %v", err)
	}
	if _, err := svc.Authenticate(loginRes.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expected old session revoked after CLI reset, got %v", err)
	}
	if _, err := svc.Login("admin", "CliResetPass9!", "127.0.0.1", "ua"); err != nil {
		t.Fatalf("expected login with CLI-reset password to succeed: %v", err)
	}
}

func TestAccountsAdminPrivacySafeStatsResetAndGraceDelete(t *testing.T) {
	svc, store, advance := openTestPlatform(t, "")
	_, _ = svc.EnsureDefaultAdmin("admin", "CustomAdminPass!")
	admLogin, err := svc.Login("admin", "CustomAdminPass!", "127.0.0.1", "web")
	if err != nil {
		t.Fatal(err)
	}
	admID := admLogin.Admin.AdminID

	acc, err := svc.CreateAccountByAdmin(admID, "alice", "alice@example.com", "TempPass123!", "127.0.0.1")
	if err != nil {
		t.Fatalf("CreateAccountByAdmin: %v", err)
	}
	if !acc.MustChangePassword || acc.Username != "alice" {
		t.Fatalf("unexpected created account: %+v", acc)
	}


 for _,kind:=range []string{"media","mount"}{
 if _,err:=store.DB().Exec("INSERT INTO account_library_records(account_id,kind,entity_key,digest,ciphertext,deleted,source_count) VALUES (?,?, 'key','digest','secret',0, CASE WHEN ?='media' THEN 1 ELSE 0 END)",acc.AccountID,kind,kind);err!=nil{t.Fatal(err)}
 }
 rows,total,err:=svc.ListAccounts("alice","",20,0)
 if err!=nil||total!=1||len(rows)!=1||rows[0].ItemCount!=1||rows[0].FileCount!=1||rows[0].SourceCounts["mount"]!=1{t.Fatal(rows,total,err)}
 if err:=svc.UpdateAccountQuotas(admID,acc.AccountID,nil,nil,"");err!=nil{t.Fatal(err)}
 if err:=svc.ResetAccountPassword(admID,acc.AccountID,"New-password-567!","");err!=nil{t.Fatal(err)}
 if err:=svc.ScheduleDeleteAccount(admID,acc.AccountID,"");err!=nil{t.Fatal(err)}
 if err:=svc.RestoreAccount(admID,acc.AccountID,"");err!=nil{t.Fatal(err)}
 if err:=svc.ScheduleDeleteAccount(admID,acc.AccountID,"");err!=nil{t.Fatal(err)}
 advance(AccountDeletionGracePeriod+time.Minute)
 if n,err:=svc.PurgeExpiredDeletedAccounts();n!=1||err!=nil{t.Fatal(n,err)}
 var n int
 if err:=store.ReadDB().QueryRow("SELECT COUNT(*) FROM account_library_records WHERE account_id=?",acc.AccountID).Scan(&n);err!=nil||n!=0{t.Fatal(n,err)}
}
