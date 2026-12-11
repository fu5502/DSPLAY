package account

import (
	"context"
	"crypto/rand"
	"database/sql"
	"fmt"
	"math/big"
	"strings"
	"time"

	"github.com/google/uuid"

	"io.github.fu5502/media_library/internal/applog"
	"io.github.fu5502/media_library/internal/mailer"
	"io.github.fu5502/media_library/internal/security"
)

const (
	emailCodePurposeVerify = "verify"
	emailCodePurposeReset  = "reset"

	emailCodeTTL        = 15 * time.Minute
	emailCodeCooldown   = 60 * time.Second
	emailCodeMaxAttempt = 5
)

// SetMailer wires transactional email. A nil or disabled mailer turns every
// email endpoint into a no-op that still succeeds, so older deployments keep
// working without configuration.
func (s *Service) SetMailer(m *mailer.Mailer) {
	s.mail = m
}

// MailEnabled reports whether registration and reset emails can be sent.
func (s *Service) MailEnabled() bool {
	return s != nil && s.mail != nil && s.mail.Enabled()
}

func (s *Service) generateEmailCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

func (s *Service) storeEmailCode(email, purpose, code string) error {
	salt, hash, err := security.HashSecret(code)
	if err != nil {
		return err
	}
	now := s.nowFn()
	_, err = s.store.DB().Exec(`
		INSERT INTO email_codes(id, email, purpose, code_hash, attempts, created_at, expires_at)
		VALUES (?, ?, ?, ?, 0, ?, ?)`,
		uuid.NewString(), strings.ToLower(strings.TrimSpace(email)), purpose, salt+"$"+hash,
		now.UnixMilli(), now.Add(emailCodeTTL).UnixMilli(),
	)
	return err
}

// ensureEmailCooldown rejects a second send for the same address within a
// minute. It also reports whether any code was sent recently.
func (s *Service) ensureEmailCooldown(email, purpose string) error {
	var last int64
	err := s.store.ReadDB().QueryRow(`
		SELECT COALESCE(MAX(created_at), 0) FROM email_codes
		WHERE email = ? AND purpose = ?`,
		strings.ToLower(strings.TrimSpace(email)), purpose,
	).Scan(&last)
	if err != nil {
		return err
	}
	if last > 0 && s.nowFn().UnixMilli()-last < emailCodeCooldown.Milliseconds() {
		return &RateLimitError{RetryAfterSec: 60}
	}
	return nil
}

// consumeEmailCode verifies a code for the newest matching row and marks it
// used. Each wrong attempt is counted; five wrong attempts invalidate the code.
func (s *Service) consumeEmailCode(email, purpose, code string) error {
	email = strings.ToLower(strings.TrimSpace(email))
	code = strings.TrimSpace(code)
	if email == "" || code == "" {
		return fmt.Errorf("%w: email and code are required", ErrInvalidInput)
	}
	var (
		id      string
		hash    string
		expires int64
	)
	err := s.store.ReadDB().QueryRow(`
		SELECT id, code_hash, expires_at FROM email_codes
		WHERE email = ? AND purpose = ? AND consumed_at IS NULL
		ORDER BY created_at DESC LIMIT 1`,
		email, purpose,
	).Scan(&id, &hash, &expires)
	if err == sql.ErrNoRows {
		return fmt.Errorf("%w: verification code is invalid or expired", ErrInvalidInput)
	}
	if err != nil {
		return err
	}
	now := s.nowFn()
	if now.UnixMilli() > expires {
		_, _ = s.store.DB().Exec(`UPDATE email_codes SET consumed_at = ? WHERE id = ?`, now.UnixMilli(), id)
		return fmt.Errorf("%w: verification code is invalid or expired", ErrInvalidInput)
	}
	parts := strings.SplitN(hash, "$", 2)
	ok := len(parts) == 2 && security.VerifySecret(code, parts[0], parts[1])
	if !ok {
		res, uErr := s.store.DB().Exec(`UPDATE email_codes SET attempts = attempts + 1 WHERE id = ?`, id)
		if uErr == nil {
			var attempts int
			_ = s.store.ReadDB().QueryRow(`SELECT attempts FROM email_codes WHERE id = ?`, id).Scan(&attempts)
			if attempts >= emailCodeMaxAttempt {
				_, _ = s.store.DB().Exec(`UPDATE email_codes SET consumed_at = ? WHERE id = ?`, now.UnixMilli(), id)
			}
			_ = res
		}
		return fmt.Errorf("%w: verification code is invalid or expired", ErrInvalidInput)
	}
	if _, err := s.store.DB().Exec(`UPDATE email_codes SET consumed_at = ? WHERE id = ?`, now.UnixMilli(), id); err != nil {
		return err
	}
	return nil
}

func (s *Service) sendEmail(to, subject, text string) {
	if !s.MailEnabled() {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err := s.mail.Send(ctx, to, subject, text); err != nil {
		applog.Warnf("account", "发送邮件失败 (%s): %v", subject, err)
	}
}

// sendRegistrationVerification emails the first verification code right after
// registration. Failures are logged, never surfaced to the caller.
func (s *Service) sendRegistrationVerification(email string) {
	code, err := s.generateEmailCode()
	if err != nil {
		return
	}
	if err := s.storeEmailCode(email, emailCodePurposeVerify, code); err != nil {
		applog.Warnf("account", "写入注册验证码失败: %v", err)
		return
	}
	name := s.store.GetServerSettings().ServerName
	if name == "" {
		name = "媒体库"
	}
	s.sendEmail(email, fmt.Sprintf("%s 邮箱验证码", name), fmt.Sprintf(
		"你好，\n\n你的 %s 账号已创建。邮箱验证码：%s\n\n验证码 15 分钟内有效。如果不是你本人操作，请忽略本邮件。",
		name, code,
	))
}

// SendEmailVerificationCode emails a code to the account's own address.
func (s *Service) SendEmailVerificationCode(p *Principal) error {
	if p == nil {
		return ErrUnauthorized
	}
	var email sql.NullString
	var verified int
	if err := s.store.ReadDB().QueryRow(`SELECT email, email_verified FROM accounts WHERE id = ?`, p.AccountID).
		Scan(&email, &verified); err != nil {
		return err
	}
	if strings.TrimSpace(email.String) == "" {
		return fmt.Errorf("%w: account has no email address", ErrInvalidInput)
	}
	if verified != 0 {
		return fmt.Errorf("%w: email is already verified", ErrConflict)
	}
	if !s.MailEnabled() {
		return fmt.Errorf("%w: email delivery is not configured", ErrInvalidInput)
	}
	if err := s.ensureEmailCooldown(email.String, emailCodePurposeVerify); err != nil {
		return err
	}
	code, err := s.generateEmailCode()
	if err != nil {
		return err
	}
	if err := s.storeEmailCode(email.String, emailCodePurposeVerify, code); err != nil {
		return err
	}
	name := s.store.GetServerSettings().ServerName
	if name == "" {
		name = "媒体库"
	}
	s.sendEmail(email.String, fmt.Sprintf("%s 邮箱验证码", name), fmt.Sprintf(
		"你好，\n\n你正在验证 %s 账号的邮箱。验证码：%s\n\n验证码 15 分钟内有效。如果不是你本人操作，请忽略本邮件。",
		name, code,
	))
	return nil
}

// VerifyEmailCode commits an emailed code and marks the account email verified.
func (s *Service) VerifyEmailCode(p *Principal, code string) error {
	if p == nil {
		return ErrUnauthorized
	}
	var email sql.NullString
	if err := s.store.ReadDB().QueryRow(`SELECT email FROM accounts WHERE id = ?`, p.AccountID).
		Scan(&email); err != nil {
		return err
	}
	if strings.TrimSpace(email.String) == "" {
		return fmt.Errorf("%w: account has no email address", ErrInvalidInput)
	}
	if err := s.consumeEmailCode(email.String, emailCodePurposeVerify, code); err != nil {
		return err
	}
	now := s.nowFn().UnixMilli()
	_, err := s.store.DB().Exec(`UPDATE accounts SET email_verified = 1, updated_at = ? WHERE id = ?`, now, p.AccountID)
	return err
}

// RequestPasswordReset emails a reset code when the address belongs to an
// account. It never reveals whether the address exists.
func (s *Service) RequestPasswordReset(email, ip string) error {
	email = strings.ToLower(strings.TrimSpace(email))
	if email == "" {
		return fmt.Errorf("%w: email is required", ErrInvalidInput)
	}
	if !s.MailEnabled() {
		return fmt.Errorf("%w: email delivery is not configured", ErrInvalidInput)
	}
	var accountID, username string
	err := s.store.ReadDB().QueryRow(`SELECT id, username FROM accounts WHERE email = ? AND status = 'active'`, email).
		Scan(&accountID, &username)
	if err == sql.ErrNoRows {
		return nil
	}
	if err != nil {
		return err
	}
	if err := s.ensureEmailCooldown(email, emailCodePurposeReset); err != nil {
		return err
	}
	code, err := s.generateEmailCode()
	if err != nil {
		return err
	}
	if err := s.storeEmailCode(email, emailCodePurposeReset, code); err != nil {
		return err
	}
	name := s.store.GetServerSettings().ServerName
	if name == "" {
		name = "媒体库"
	}
	s.sendEmail(email, fmt.Sprintf("%s 密码重置验证码", name), fmt.Sprintf(
		"你好，\n\n你正在重置 %s 账号 %s 的密码。验证码：%s\n\n验证码 15 分钟内有效。重置后，已加密的媒体库数据将无法解密，请确认你了解这一点后再继续。\n\n如果不是你本人操作，请忽略本邮件。",
		name, username, code,
	))
	return nil
}

// ResetPasswordWithCode verifies an emailed reset code, replaces the password,
// revokes sessions and clears E2EE wraps (the client no longer holds the key).
func (s *Service) ResetPasswordWithCode(email, code, newPassword, ip string) error {
	email = strings.ToLower(strings.TrimSpace(email))
	if err := validatePassword(newPassword); err != nil {
		return err
	}
	var accountID string
	err := s.store.ReadDB().QueryRow(`SELECT id FROM accounts WHERE email = ? AND status = 'active'`, email).
		Scan(&accountID)
	if err == sql.ErrNoRows {
		return fmt.Errorf("%w: verification code is invalid or expired", ErrInvalidInput)
	}
	if err != nil {
		return err
	}
	if err := s.consumeEmailCode(email, emailCodePurposeReset, code); err != nil {
		return err
	}
	salt, hash, err := security.HashSecret(newPassword)
	if err != nil {
		return err
	}
	now := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if _, err = tx.Exec(`UPDATE accounts SET password_salt = ?, password_hash = ?, must_change_password = 0, updated_at = ? WHERE id = ?`,
		salt, hash, now, accountID); err != nil {
		return err
	}
	if _, err = tx.Exec(`DELETE FROM account_key_wraps WHERE account_id = ?`, accountID); err != nil {
		return err
	}
	if _, err = tx.Exec(`DELETE FROM sessions WHERE account_id = ?`, accountID); err != nil {
		return err
	}
	if err = security.WriteAuditTx(tx, now, security.AuditEntry{
		ActorType:  "account",
		ActorID:    accountID,
		AccountID:  accountID,
		Action:     "account.password_reset_email",
		TargetType: "account",
		TargetID:   accountID,
		IP:         ip,
	}); err != nil {
		return err
	}
	return tx.Commit()
}
