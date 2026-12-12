package account

import (
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"regexp"
	"strings"
	"testing"
	"time"

	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/mailer"
)

type outboundMail struct {
	To      string
	Subject string
	Text    string
}

// mailCapture starts a fake Resend endpoint and returns the mail channel.
func mailCapture(t *testing.T) (*httptest.Server, chan outboundMail) {
	t.Helper()
	mails := make(chan outboundMail, 16)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			w.WriteHeader(http.StatusMethodNotAllowed)
			return
		}
		var payload struct {
			To      []string `json:"to"`
			Subject string   `json:"subject"`
			Text    string   `json:"text"`
		}
		_ = json.NewDecoder(r.Body).Decode(&payload)
		to := ""
		if len(payload.To) > 0 {
			to = payload.To[0]
		}
		mails <- outboundMail{To: to, Subject: payload.Subject, Text: payload.Text}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"id":"test-mail"}`))
	}))
	t.Cleanup(srv.Close)
	t.Setenv("LIBRARY_MAIL_RESEND_API_KEY", "test-key")
	t.Setenv("LIBRARY_MAIL_FROM", "DSplay <no-reply@mail.example.com>")
	t.Setenv("LIBRARY_MAIL_ENDPOINT", srv.URL)
	return srv, mails
}

var codePattern = regexp.MustCompile(`\b(\d{6})\b`)

func mustCode(t *testing.T, m outboundMail) string {
	t.Helper()
	hit := codePattern.FindStringSubmatch(m.Text)
	if len(hit) != 2 {
		t.Fatalf("邮件正文中没有 6 位验证码: %q", m.Text)
	}
	return hit[1]
}

func TestEmailVerificationFlow(t *testing.T) {
	svc, store, advance := openTestAccountSvc(t)

	// Registration runs before the mailer is wired, so no code is sent yet.
	res, err := svc.Register(RegisterRequest{
		Username: "alice",
		Email:    "Alice@Example.com",
		Password: "secret123456",
		Device:   DeviceInput{Class: db.DeviceClassDesktop, Platform: "windows", Name: "PC"},
	}, "10.1.0.1")
	if err != nil {
		t.Fatalf("register: %v", err)
	}
	if res.Principal == nil {
		t.Fatal("register returned no principal")
	}
	var verified int
	if err := store.ReadDB().QueryRow(`SELECT email_verified FROM accounts WHERE id = ?`, res.Principal.AccountID).
		Scan(&verified); err != nil || verified != 0 {
		t.Fatalf("email_verified after register = %d err=%v, want 0", verified, err)
	}

	_, mails := mailCapture(t)
	svc.SetMailer(mailer.NewFromEnv())
	if !svc.MailEnabled() {
		t.Fatal("mailer should be enabled")
	}

	if err := svc.SendEmailVerificationCode(res.Principal); err != nil {
		t.Fatalf("send verification code: %v", err)
	}
	mail := <-mails
	if mail.To != "alice@example.com" {
		t.Fatalf("mail recipient = %q, want alice@example.com", mail.To)
	}
	code := mustCode(t, mail)

	if err := svc.VerifyEmailCode(res.Principal, "abcdef"); !errors.Is(err, ErrInvalidInput) {
		t.Fatalf("verify with wrong code: got %v, want ErrInvalidInput", err)
	}
	if err := svc.VerifyEmailCode(res.Principal, code); err != nil {
		t.Fatalf("verify with emailed code: %v", err)
	}
	if err := store.ReadDB().QueryRow(`SELECT email_verified FROM accounts WHERE id = ?`, res.Principal.AccountID).
		Scan(&verified); err != nil || verified != 1 {
		t.Fatalf("email_verified after verify = %d err=%v, want 1", verified, err)
	}

	// A consumed code must not be reusable.
	if err := svc.VerifyEmailCode(res.Principal, code); !errors.Is(err, ErrInvalidInput) {
		t.Fatalf("reusing code: got %v, want ErrInvalidInput", err)
	}
	if err := svc.SendEmailVerificationCode(res.Principal); !errors.Is(err, ErrConflict) {
		t.Fatalf("sending after verification: got %v, want ErrConflict", err)
	}
	_ = advance
}

func TestEmailCodeCooldown(t *testing.T) {
	svc, _, advance := openTestAccountSvc(t)
	svc.SetMailer(nil)
	res, err := svc.Register(RegisterRequest{
		Username: "bob",
		Email:    "bob@example.com",
		Password: "secret123456",
		Device:   DeviceInput{Class: db.DeviceClassDesktop},
	}, "10.2.0.1")
	if err != nil {
		t.Fatalf("register: %v", err)
	}

	_, mails := mailCapture(t)
	svc.SetMailer(mailer.NewFromEnv())
	if err := svc.SendEmailVerificationCode(res.Principal); err != nil {
		t.Fatalf("first send: %v", err)
	}
	<-mails

	advance(30 * time.Second)
	if err := svc.SendEmailVerificationCode(res.Principal); !errors.Is(err, ErrRateLimited) {
		t.Fatalf("second send within cooldown: got %v, want ErrRateLimited", err)
	}
	advance(31 * time.Second)
	if err := svc.SendEmailVerificationCode(res.Principal); err != nil {
		t.Fatalf("send after cooldown: %v", err)
	}
	<-mails
}

func TestPasswordResetFlow(t *testing.T) {
	svc, store, _ := openTestAccountSvc(t)
	svc.SetMailer(nil)
	const oldPassword = "oldpassword1"
	res, err := svc.Register(RegisterRequest{
		Username: "carol",
		Email:    "carol@example.com",
		Password: oldPassword,
		Device:   DeviceInput{Class: db.DeviceClassDesktop},
	}, "10.3.0.1")
	if err != nil {
		t.Fatalf("register: %v", err)
	}
	if _, err := store.DB().Exec(`
		INSERT INTO account_key_wraps(id, account_id, wrap_type, subject_id, kdf_alg, kdf_salt, kdf_params_json, wrapped_hk, key_epoch, created_at, updated_at)
		VALUES ('wrap-1', ?, 'account_password', ?, 'pbkdf2', 'salt', '{}', 'wrapped', 1, 1, 1)`,
		res.Principal.AccountID, res.Principal.AccountID); err != nil {
		t.Fatalf("seed key wrap: %v", err)
	}

	_, mails := mailCapture(t)
	svc.SetMailer(mailer.NewFromEnv())

	// Unknown addresses must not leak their existence.
	if err := svc.RequestPasswordReset("nobody@example.com", "10.3.0.2"); err != nil {
		t.Fatalf("unknown address should be a silent no-op: %v", err)
	}
	if len(mails) != 0 {
		t.Fatalf("unexpected mail for unknown address: %d", len(mails))
	}

	if err := svc.RequestPasswordReset("Carol@Example.com", "10.3.0.3"); err != nil {
		t.Fatalf("request reset: %v", err)
	}
	mail := <-mails
	if mail.To != "carol@example.com" {
		t.Fatalf("reset mail recipient = %q", mail.To)
	}
	if !strings.Contains(mail.Subject, "密码重置") {
		t.Fatalf("reset mail subject = %q", mail.Subject)
	}
	code := mustCode(t, mail)

	const newPassword = "newpassword2"
	if err := svc.ResetPasswordWithCode("carol@example.com", "999999x", newPassword, "10.3.0.4"); !errors.Is(err, ErrInvalidInput) {
		t.Fatalf("wrong reset code: got %v, want ErrInvalidInput", err)
	}
	if err := svc.ResetPasswordWithCode("carol@example.com", code, newPassword, "10.3.0.5"); err != nil {
		t.Fatalf("reset password: %v", err)
	}

	if _, err := svc.Login(LoginRequest{Username: "carol", Password: oldPassword, Device: DeviceInput{Class: db.DeviceClassDesktop}}, "10.3.0.6"); !errors.Is(err, ErrInvalidCredentials) {
		t.Fatalf("login with old password: got %v, want ErrInvalidCredentials", err)
	}
	if _, err := svc.Login(LoginRequest{Username: "carol", Password: newPassword, Device: DeviceInput{Class: db.DeviceClassDesktop}}, "10.3.0.7"); err != nil {
		t.Fatalf("login with new password: %v", err)
	}

	// Old sessions are revoked and E2EE wraps are cleared.
	if _, err := svc.Authenticate(res.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("old token after reset: got %v, want ErrUnauthorized", err)
	}
	var wraps int
	if err := store.ReadDB().QueryRow(`SELECT COUNT(*) FROM account_key_wraps WHERE account_id = ?`, res.Principal.AccountID).Scan(&wraps); err != nil || wraps != 0 {
		t.Fatalf("key wraps after reset = %d err=%v, want 0", wraps, err)
	}
}
