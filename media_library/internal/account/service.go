package account

import (
	"database/sql"
	"errors"
	"fmt"
	"regexp"
	"strings"
	"time"

	"github.com/google/uuid"

	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/keyring"
	"io.github.fu5502/media_library/internal/mailer"
	"io.github.fu5502/media_library/internal/security"
)

const (
	UserTokenPrefix       = "usr_"
	LoginTicketPrefix     = "tkt_"
	DefaultUserSessionTTL = 30 * 24 * time.Hour
	LoginTicketTTL        = 5 * time.Minute
	minPasswordLength     = 8

	defaultRegisterLimit  = 5
	defaultRegisterWindow = time.Hour
	loginIPBurstLimit     = 30
	loginIPBurstWindow    = 5 * time.Minute
	lastSeenTouchInterval = 60 * 1000 // ms
)

var (
	reUsername = regexp.MustCompile(`^[a-zA-Z0-9_.-]{3,32}$`)
	reEmail    = regexp.MustCompile(`^[^@\s]+@[^@\s]+\.[^@\s]+$`)
)

type DeviceInput struct {
	DeviceID   string `json:"device_id,omitempty"`
	Class      string `json:"class"`
	Platform   string `json:"platform"`
	Name       string `json:"name"`
	AppVersion string `json:"app_version"`
}

type KeyWrapInput struct {
	WrapType      string `json:"wrap_type"`
	KdfAlg        string `json:"kdf_alg"`
	KdfSalt       string `json:"kdf_salt"`
	KdfParamsJSON string `json:"kdf_params_json"`
	WrappedHK     string `json:"wrapped_hk"`
	KeyEpoch      int    `json:"key_epoch,omitempty"`
}

type RegisterRequest struct {
	Username   string `json:"username"`
	Email      string `json:"email,omitempty"`
	Password   string `json:"password"`
	InviteCode string `json:"invite_code,omitempty"`

	DisplayLang  string         `json:"display_lang,omitempty"`
	RecoveryCode string         `json:"recovery_code,omitempty"`
	Device       DeviceInput    `json:"device"`
	KeyWraps     []KeyWrapInput `json:"key_wraps,omitempty"`
}

type LoginRequest struct {
	Username string `json:"username"`
	Password string `json:"password"`

	Device DeviceInput `json:"device"`
}

type ChangePasswordRequest struct {
	OldPassword     string        `json:"old_password"`
	NewPassword     string        `json:"new_password"`
	RecoveryCode    string        `json:"recovery_code,omitempty"`
	NewAccountWrap  *KeyWrapInput `json:"new_account_wrap,omitempty"`
	NewRecoveryWrap *KeyWrapInput `json:"new_recovery_wrap,omitempty"`
}

type RecoverPasswordRequest struct {
	Username       string        `json:"username"`
	RecoveryCode   string        `json:"recovery_code"`
	NewPassword    string        `json:"new_password"`
	NewAccountWrap *KeyWrapInput `json:"new_account_wrap,omitempty"`
}

type Profile struct {
	ID       string `json:"id"`
	Username string `json:"username"`
	Nickname string `json:"nickname"`
	Avatar   string `json:"avatar"`
}

type AuthResult struct {
	Account Profile `json:"account"`

	AccessToken string `json:"access_token,omitempty"`
	TokenID     string `json:"token_id,omitempty"`
	ExpiresAt   int64  `json:"expires_at,omitempty"`

	MustChangePassword bool `json:"must_change_password,omitempty"`

	Principal *Principal        `json:"principal,omitempty"`
	KeyWraps  []keyring.KeyWrap `json:"key_wraps,omitempty"`
}

type Service struct {
	store          *db.Store
	limiter        *security.LoginLimiter
	nowFn          func() time.Time
	registerLimit  int
	registerWindow time.Duration
	mail           *mailer.Mailer
}

func NewService(store *db.Store, limiter *security.LoginLimiter) *Service {
	if limiter == nil {
		limiter = security.NewLoginLimiter()
	}
	return &Service{
		store:          store,
		limiter:        limiter,
		nowFn:          time.Now,
		registerLimit:  defaultRegisterLimit,
		registerWindow: defaultRegisterWindow,
	}
}

func (s *Service) SetClock(fn func() time.Time) {
	if fn != nil {
		s.nowFn = fn
		s.limiter.SetClock(fn)
	}
}

func normalizeDeviceInput(in DeviceInput) (DeviceInput, error) {
	class := strings.TrimSpace(in.Class)
	if class == "" {
		class = db.DeviceClassWeb
	}
	if !IsValidDeviceClass(class) {
		return DeviceInput{}, fmt.Errorf("%w: unsupported device class %q", ErrInvalidInput, class)
	}
	return DeviceInput{
		DeviceID:   strings.TrimSpace(in.DeviceID),
		Class:      class,
		Platform:   strings.TrimSpace(in.Platform),
		Name:       strings.TrimSpace(in.Name),
		AppVersion: strings.TrimSpace(in.AppVersion),
	}, nil
}

func validatePassword(pw string) error {
	if len(pw) < minPasswordLength {
		return fmt.Errorf("%w: password must be at least %d characters", ErrInvalidInput, minPasswordLength)
	}
	return nil
}

func toKeyringWrap(accountID, subjectID string, in KeyWrapInput) (keyring.KeyWrap, error) {
	w := keyring.KeyWrap{
		AccountID:     accountID,
		WrapType:      strings.TrimSpace(in.WrapType),
		SubjectID:     strings.TrimSpace(subjectID),
		KdfAlg:        strings.TrimSpace(in.KdfAlg),
		KdfSalt:       strings.TrimSpace(in.KdfSalt),
		KdfParamsJSON: strings.TrimSpace(in.KdfParamsJSON),
		WrappedHK:     strings.TrimSpace(in.WrappedHK),
		KeyEpoch:      in.KeyEpoch,
	}
	if err := keyring.ValidateWrap(w); err != nil {
		return keyring.KeyWrap{}, fmt.Errorf("%w: %v", ErrInvalidInput, err)
	}
	return w, nil
}

func (s *Service) Register(req RegisterRequest, ip string) (*AuthResult, error) {
	cfg := s.store.GetServerSettings()
	if cfg.RegistrationMode == db.RegistrationModeClosed {
		return nil, ErrRegistrationClosed
	}

	clientIP := strings.TrimSpace(ip)
	if !s.limiter.AllowWindow("register:"+clientIP, s.registerLimit, s.registerWindow) {
		return nil, &RateLimitError{RetryAfterSec: int(s.registerWindow.Seconds())}
	}

	user := strings.TrimSpace(req.Username)
	if !reUsername.MatchString(user) {
		return nil, fmt.Errorf("%w: username must be 3-32 chars [a-zA-Z0-9_.-]", ErrInvalidInput)
	}
	if err := validatePassword(req.Password); err != nil {
		return nil, err
	}
	var emailPtr *string
	if email := strings.ToLower(strings.TrimSpace(req.Email)); email != "" {
		if !reEmail.MatchString(email) {
			return nil, fmt.Errorf("%w: invalid email address", ErrInvalidInput)
		}
		emailPtr = &email
	}
	dev, err := normalizeDeviceInput(req.Device)
	if err != nil {
		return nil, err
	}
	var recSalt, recHash string
	if rec := strings.TrimSpace(req.RecoveryCode); rec != "" {
		if len(rec) < minPasswordLength {
			return nil, fmt.Errorf("%w: recovery_code too short", ErrInvalidInput)
		}
		recSalt, recHash, err = security.HashSecret(rec)
		if err != nil {
			return nil, err
		}
	}

	accID := uuid.NewString()
	wraps := make([]keyring.KeyWrap, 0, len(req.KeyWraps))
	for _, kw := range req.KeyWraps {
		if kw.WrapType != keyring.WrapAccountPassword && kw.WrapType != keyring.WrapRecoveryCode {
			return nil, fmt.Errorf("%w: unsupported registration wrap_type %q", ErrInvalidInput, kw.WrapType)
		}
		w, err := toKeyringWrap(accID, accID, kw)
		if err != nil {
			return nil, err
		}
		wraps = append(wraps, w)
	}

	salt, hash, err := security.HashSecret(req.Password)
	if err != nil {
		return nil, err
	}
	rawToken, tokenID, tokenHash, err := security.GenerateOpaqueToken(UserTokenPrefix)
	if err != nil {
		return nil, err
	}

	now := s.nowFn()
	nowMs := now.UnixMilli()
	expiresAt := now.Add(DefaultUserSessionTTL).UnixMilli()

	tx, err := s.store.DB().Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	if cfg.RegistrationMode == db.RegistrationModeInvite {
		code := strings.ToUpper(strings.TrimSpace(req.InviteCode))
		if code == "" {
			return nil, ErrInvalidInvite
		}
		res, err := tx.Exec(`
			UPDATE invite_codes
			SET used_count = used_count + 1
			WHERE code = ? AND revoked = 0 AND used_count < max_uses
			  AND (expires_at IS NULL OR expires_at > ?)`,
			code, nowMs,
		)
		if err != nil {
			return nil, err
		}
		if n, _ := res.RowsAffected(); n == 0 {
			return nil, ErrInvalidInvite
		}
	}

	if _, err := tx.Exec(`
		INSERT INTO accounts(
			id, username, email, password_salt, password_hash, must_change_password,
			status, registered_ip, last_active_at, created_at, updated_at, recovery_salt, recovery_hash
		) VALUES (?, ?, ?, ?, ?, 0, 'active', ?, ?, ?, ?, ?, ?)`,
		accID, user, emailPtr, salt, hash, clientIP, nowMs, nowMs, nowMs, recSalt, recHash,
	); err != nil {
		if isUniqueErr(err) {
			return nil, fmt.Errorf("%w: username or email already exists", ErrConflict)
		}
		return nil, err
	}

	devID, err := upsertDeviceTx(tx, accID, dev, nowMs)
	if err != nil {
		return nil, err
	}

	if _, err := tx.Exec(`
		INSERT INTO sessions(token_id, account_id, device_id, token_hash, ip, created_at, last_used_at, expires_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
		tokenID, accID, devID, tokenHash, clientIP, nowMs, nowMs, expiresAt,
	); err != nil {
		return nil, err
	}

	for _, w := range wraps {
		if err := keyring.UpsertWrapTx(tx, nowMs, w); err != nil {
			return nil, err
		}
	}

	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    accID,
		AccountID:  accID,
		Action:     "account.registered",
		TargetType: "account",
		TargetID:   accID,
		IP:         clientIP,
		Detail:     map[string]any{"registration_mode": cfg.RegistrationMode},
	}); err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	if emailPtr != nil && s.MailEnabled() {
		go s.sendRegistrationVerification(*emailPtr)
	}

	return s.buildAuthResult(rawToken, tokenID, expiresAt, accID, devID, false)
}

func (s *Service) Login(req LoginRequest, ip string) (*AuthResult, error) {
	user := strings.TrimSpace(req.Username)
	if user == "" || req.Password == "" {
		return nil, ErrInvalidCredentials
	}
	dev, err := normalizeDeviceInput(req.Device)
	if err != nil {
		return nil, err
	}
	clientIP := strings.TrimSpace(ip)
	if !s.limiter.AllowWindow("user:ip_burst:"+clientIP, loginIPBurstLimit, loginIPBurstWindow) {
		return nil, &RateLimitError{RetryAfterSec: int(loginIPBurstWindow.Seconds())}
	}

	userKey := "user:id:" + strings.ToLower(user)
	if locked, retry := s.limiter.CheckLockout(userKey); locked {
		return nil, &RateLimitError{RetryAfterSec: retry}
	}

	// Accounts can sign in with a username or email.
	var (
		accID              string
		salt, hash, status string
		mustChange         int
	)
	err = s.store.ReadDB().QueryRow(`
		SELECT a.id, a.password_salt, a.password_hash, a.status, a.must_change_password
		FROM accounts a
		WHERE a.username = ? OR (a.email IS NOT NULL AND a.email = ?)`,
		user, strings.ToLower(user),
	).Scan(&accID, &salt, &hash, &status, &mustChange)
	if err == nil {
		if !security.VerifySecret(req.Password, salt, hash) {
			s.recordLoginFailure(userKey, "account", accID, accID, clientIP)
			return nil, ErrInvalidCredentials
		}
		if status == "disabled" {
			return nil, ErrAccountDisabled
		}
		if status == "pending_delete" {
			return nil, ErrAccountPendingDelete
		}
		if status != "active" {
			return nil, ErrAccountDisabled
		}
		s.limiter.RecordSuccess(userKey)
		return s.issueSession(accID, mustChange == 1, dev, clientIP)
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	s.recordLoginFailure(userKey, "anonymous", user, "", clientIP)
	return nil, ErrInvalidCredentials
}

func (s *Service) recordLoginFailure(userKey, actorType, actorID, accID, ip string) {
	s.limiter.RecordFailure(userKey)
	_ = security.WriteAudit(s.store, security.AuditEntry{
		ActorType: actorType,
		ActorID:   actorID,
		AccountID: accID,
		Action:    "account.login_failed",
		IP:        ip,
	})
}

func (s *Service) issueSession(
	accID string,
	mustChange bool,
	dev DeviceInput,
	clientIP string,
) (*AuthResult, error) {
	rawToken, tokenID, tokenHash, err := security.GenerateOpaqueToken(UserTokenPrefix)
	if err != nil {
		return nil, err
	}
	now := s.nowFn()
	nowMs := now.UnixMilli()
	expiresAt := now.Add(DefaultUserSessionTTL).UnixMilli()

	tx, err := s.store.DB().Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	devID, err := upsertDeviceTx(tx, accID, dev, nowMs)
	if err != nil {
		return nil, err
	}
	if _, err := tx.Exec(`
		INSERT INTO sessions(token_id, account_id, device_id, token_hash, ip, created_at, last_used_at, expires_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
		tokenID, accID, devID, tokenHash, clientIP, nowMs, nowMs, expiresAt,
	); err != nil {
		return nil, err
	}
	if accID != "" {
		if _, err := tx.Exec(`UPDATE accounts SET last_active_at = ? WHERE id = ?`, nowMs, accID); err != nil {
			return nil, err
		}
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    accID,
		AccountID:  accID,
		Action:     "account.login",
		TargetType: "session",
		TargetID:   tokenID,
		IP:         clientIP,
	}); err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return s.buildAuthResult(rawToken, tokenID, expiresAt, accID, devID, mustChange)
}

func upsertDeviceTx(tx *sql.Tx, accountID string, dev DeviceInput, nowMs int64) (string, error) {
	if dev.DeviceID != "" {
		res, err := tx.Exec(`
			UPDATE devices
			SET device_class = ?, platform = ?, name = ?, app_version = ?, last_seen_at = ?
			WHERE id = ? AND account_id = ?`,
			dev.Class, dev.Platform, dev.Name, dev.AppVersion, nowMs, dev.DeviceID, accountID,
		)
		if err != nil {
			return "", err
		}
		if n, _ := res.RowsAffected(); n > 0 {
			return dev.DeviceID, nil
		}
	}
	devID := uuid.NewString()
	if _, err := tx.Exec(`
		INSERT INTO devices(id, account_id, device_class, platform, name, app_version, last_seen_at, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
		devID, accountID, dev.Class, dev.Platform, dev.Name, dev.AppVersion, nowMs, nowMs,
	); err != nil {
		return "", err
	}
	return devID, nil
}

// Authenticate validates an opaque usr_ session token and resolves the account and device.
func (s *Service) Authenticate(rawToken string) (*Principal, error) {
	tok := strings.TrimSpace(rawToken)
	if !strings.HasPrefix(tok, UserTokenPrefix) {
		return nil, ErrUnauthorized
	}
	tokenHash := security.HashToken(tok)
	nowMs := s.nowFn().UnixMilli()

	var p Principal
	var lastUsedAt int64
	err := s.store.ReadDB().QueryRow(`
		SELECT s.token_id, a.id, a.username, s.device_id, d.device_class, s.expires_at, s.last_used_at
		FROM sessions s JOIN accounts a ON a.id=s.account_id
		JOIN devices d ON d.id=s.device_id AND d.account_id=a.id
		WHERE s.token_hash=? AND a.status='active'`, tokenHash).Scan(
		&p.TokenID, &p.AccountID, &p.Nickname, &p.DeviceID, &p.DeviceClass, &p.ExpiresAt, &lastUsedAt)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrUnauthorized
	}
	if err != nil {
		return nil, err
	}
	if nowMs >= p.ExpiresAt {
		_, _ = s.store.DB().Exec(`DELETE FROM sessions WHERE token_id = ?`, p.TokenID)
		return nil, ErrUnauthorized
	}
	if nowMs-lastUsedAt >= lastSeenTouchInterval {
		_, _ = s.store.DB().Exec(`UPDATE sessions SET last_used_at = ? WHERE token_id = ?`, nowMs, p.TokenID)
		_, _ = s.store.DB().Exec(`UPDATE devices SET last_seen_at = ? WHERE id = ? AND account_id = ?`, nowMs, p.DeviceID, p.AccountID)
		_, _ = s.store.DB().Exec(`UPDATE accounts SET last_active_at = ? WHERE id = ?`, nowMs, p.AccountID)
	}
	return &p, nil
}

func (s *Service) Logout(rawToken string) error {
	tok := strings.TrimSpace(rawToken)
	if !strings.HasPrefix(tok, UserTokenPrefix) {
		return ErrUnauthorized
	}
	res, err := s.store.DB().Exec(`DELETE FROM sessions WHERE token_hash = ?`, security.HashToken(tok))
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return ErrUnauthorized
	}
	return nil
}

// ChangeAccountPassword updates the owner account password, optional E2EE wraps, and revokes other sessions.
func (s *Service) ChangeAccountPassword(p *Principal, req ChangePasswordRequest, ip string) error {
	if p == nil {
		return ErrUnauthorized
	}
	if err := validatePassword(req.NewPassword); err != nil {
		return err
	}

	var curSalt, curHash string
	if err := s.store.ReadDB().QueryRow(`SELECT password_salt, password_hash FROM accounts WHERE id = ?`, p.AccountID).
		Scan(&curSalt, &curHash); err != nil {
		return err
	}
	if !security.VerifySecret(req.OldPassword, curSalt, curHash) {
		return ErrInvalidCredentials
	}

	var accWrap, recWrap *keyring.KeyWrap
	if req.NewAccountWrap != nil {
		if req.NewAccountWrap.WrapType != keyring.WrapAccountPassword {
			return fmt.Errorf("%w: new_account_wrap must have wrap_type account_password", ErrInvalidInput)
		}
		w, err := toKeyringWrap(p.AccountID, p.AccountID, *req.NewAccountWrap)
		if err != nil {
			return err
		}
		accWrap = &w
	}
	if req.NewRecoveryWrap != nil {
		if req.NewRecoveryWrap.WrapType != keyring.WrapRecoveryCode {
			return fmt.Errorf("%w: new_recovery_wrap must have wrap_type recovery_code", ErrInvalidInput)
		}
		w, err := toKeyringWrap(p.AccountID, p.AccountID, *req.NewRecoveryWrap)
		if err != nil {
			return err
		}
		recWrap = &w
	}

	newSalt, newHash, err := security.HashSecret(req.NewPassword)
	if err != nil {
		return err
	}
	var recSalt, recHash string
	updateRecovery := strings.TrimSpace(req.RecoveryCode) != ""
	if updateRecovery {
		if len(strings.TrimSpace(req.RecoveryCode)) < minPasswordLength {
			return fmt.Errorf("%w: recovery_code too short", ErrInvalidInput)
		}
		recSalt, recHash, err = security.HashSecret(strings.TrimSpace(req.RecoveryCode))
		if err != nil {
			return err
		}
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if updateRecovery {
		_, err = tx.Exec(`
			UPDATE accounts
			SET password_salt = ?, password_hash = ?, recovery_salt = ?, recovery_hash = ?, must_change_password = 0, updated_at = ?
			WHERE id = ?`,
			newSalt, newHash, recSalt, recHash, nowMs, p.AccountID,
		)
	} else {
		_, err = tx.Exec(`
			UPDATE accounts
			SET password_salt = ?, password_hash = ?, must_change_password = 0, updated_at = ?
			WHERE id = ?`,
			newSalt, newHash, nowMs, p.AccountID,
		)
	}
	if err != nil {
		return err
	}

	if accWrap != nil {
		if err := keyring.UpsertWrapTx(tx, nowMs, *accWrap); err != nil {
			return err
		}
	}
	if recWrap != nil {
		if err := keyring.UpsertWrapTx(tx, nowMs, *recWrap); err != nil {
			return err
		}
	}
	if _, err := tx.Exec(`DELETE FROM sessions WHERE account_id = ? AND token_id != ?`, p.AccountID, p.TokenID); err != nil {
		return err
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    p.AccountID,
		AccountID:  p.AccountID,
		Action:     "account.password_changed",
		TargetType: "account",
		TargetID:   p.AccountID,
		IP:         strings.TrimSpace(ip),
	}); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Service) GetRecoveryWrap(username, recoveryCode, ip string) (*keyring.KeyWrap, error) {
	accID, err := s.verifyRecoveryCode(username, recoveryCode, ip)
	if err != nil {
		return nil, err
	}
	wraps, err := keyring.ListWraps(s.store, accID, []string{keyring.WrapRecoveryCode}, accID)
	if err != nil {
		return nil, err
	}
	if len(wraps) == 0 {
		return nil, ErrNotFound
	}
	w := wraps[0]
	return &w, nil
}

// RecoverAccountPassword resets the account password using the verified recovery code and optional re-wrapped HK.
func (s *Service) RecoverAccountPassword(req RecoverPasswordRequest, ip string) error {
	if err := validatePassword(req.NewPassword); err != nil {
		return err
	}
	accID, err := s.verifyRecoveryCode(req.Username, req.RecoveryCode, ip)
	if err != nil {
		return err
	}

	var accWrap *keyring.KeyWrap
	if req.NewAccountWrap != nil {
		if req.NewAccountWrap.WrapType != keyring.WrapAccountPassword {
			return fmt.Errorf("%w: new_account_wrap must have wrap_type account_password", ErrInvalidInput)
		}
		w, err := toKeyringWrap(accID, accID, *req.NewAccountWrap)
		if err != nil {
			return err
		}
		accWrap = &w
	}

	newSalt, newHash, err := security.HashSecret(req.NewPassword)
	if err != nil {
		return err
	}
	nowMs := s.nowFn().UnixMilli()

	tx, err := s.store.DB().Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`
		UPDATE accounts
		SET password_salt = ?, password_hash = ?, must_change_password = 0, updated_at = ?
		WHERE id = ?`,
		newSalt, newHash, nowMs, accID,
	); err != nil {
		return err
	}
	if accWrap != nil {
		if err := keyring.UpsertWrapTx(tx, nowMs, *accWrap); err != nil {
			return err
		}
	}
	if _, err := tx.Exec(`DELETE FROM sessions WHERE account_id = ?`, accID); err != nil {
		return err
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    accID,
		AccountID:  accID,
		Action:     "account.password_recovered",
		TargetType: "account",
		TargetID:   accID,
		IP:         strings.TrimSpace(ip),
	}); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Service) verifyRecoveryCode(username, recoveryCode, ip string) (accID string, err error) {
	user := strings.TrimSpace(username)
	code := strings.TrimSpace(recoveryCode)
	if user == "" || code == "" {
		return "", ErrInvalidCredentials
	}
	clientIP := strings.TrimSpace(ip)
	if !s.limiter.AllowWindow("recover:ip:"+clientIP, loginIPBurstLimit, loginIPBurstWindow) {
		return "", &RateLimitError{RetryAfterSec: int(loginIPBurstWindow.Seconds())}
	}
	key := "recover:user:" + strings.ToLower(user)
	if locked, retry := s.limiter.CheckLockout(key); locked {
		return "", &RateLimitError{RetryAfterSec: retry}
	}

	var recSalt, recHash, status string
	qErr := s.store.ReadDB().QueryRow(`
		SELECT a.id, COALESCE(a.recovery_salt, ''), COALESCE(a.recovery_hash, ''), a.status
		FROM accounts a
		WHERE a.username = ? OR (a.email IS NOT NULL AND a.email = ?)`,
		user, strings.ToLower(user),
	).Scan(&accID, &recSalt, &recHash, &status)
	if qErr != nil || recSalt == "" || recHash == "" || !security.VerifySecret(code, recSalt, recHash) {
		s.limiter.RecordFailure(key)
		return "", ErrInvalidCredentials
	}
	if status == "disabled" {
		return "", ErrAccountDisabled
	}
	if status == "pending_delete" {
		return "", ErrAccountPendingDelete
	}
	s.limiter.RecordSuccess(key)
	return accID, nil
}

// ScheduleSelfDelete places the owner's account into a 7-day deletion grace period,
func (s *Service) ScheduleSelfDelete(p *Principal, password, ip string) (int64, error) {
	if p == nil {
		return 0, ErrUnauthorized
	}
	if password == "" {
		return 0, ErrInvalidCredentials
	}

	var salt, hash string
	if err := s.store.ReadDB().QueryRow(`SELECT password_salt, password_hash FROM accounts WHERE id = ?`, p.AccountID).
		Scan(&salt, &hash); err != nil {
		return 0, err
	}
	if !security.VerifySecret(password, salt, hash) {
		return 0, ErrInvalidCredentials
	}

	now := s.nowFn()
	nowMs := now.UnixMilli()
	deleteAfter := now.Add(7 * 24 * time.Hour).UnixMilli()

	tx, err := s.store.DB().Begin()
	if err != nil {
		return 0, err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(`
		UPDATE accounts SET status = 'pending_delete', delete_after = ?, updated_at = ? WHERE id = ?`,
		deleteAfter, nowMs, p.AccountID,
	); err != nil {
		return 0, err
	}
	if _, err := tx.Exec(`DELETE FROM sessions WHERE account_id = ?`, p.AccountID); err != nil {
		return 0, err
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    p.AccountID,
		AccountID:  p.AccountID,
		Action:     "account.self_schedule_delete",
		TargetType: "account",
		TargetID:   p.AccountID,
		IP:         strings.TrimSpace(ip),
		Detail:     map[string]any{"delete_after": deleteAfter},
	}); err != nil {
		return 0, err
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return deleteAfter, nil
}

// ListMyKeyWraps returns only the E2EE wraps the current session principal is authorized to fetch.
func (s *Service) ListMyKeyWraps(p *Principal) ([]keyring.KeyWrap, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	return keyring.ListWraps(s.store, p.AccountID, nil, p.AccountID)
}

func (s *Service) UpsertKeyWrap(p *Principal, input KeyWrapInput, targetSubjectID, recoveryCode, ip string) (*keyring.KeyWrap, error) {
	if p == nil {
		return nil, ErrUnauthorized
	}
	wt := strings.TrimSpace(input.WrapType)
	if wt != keyring.WrapAccountPassword && wt != keyring.WrapRecoveryCode {
		return nil, ErrInvalidInput
	}
	subjectID := p.AccountID
	if targetSubjectID != "" && targetSubjectID != subjectID {
		return nil, ErrForbidden
	}
	w, err := toKeyringWrap(p.AccountID, subjectID, input)
	if err != nil {
		return nil, err
	}

	nowMs := s.nowFn().UnixMilli()
	tx, err := s.store.DB().Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	if wt == keyring.WrapRecoveryCode && strings.TrimSpace(recoveryCode) != "" {
		rec := strings.TrimSpace(recoveryCode)
		if len(rec) < minPasswordLength {
			return nil, fmt.Errorf("%w: recovery_code too short", ErrInvalidInput)
		}
		recSalt, recHash, err := security.HashSecret(rec)
		if err != nil {
			return nil, err
		}
		if _, err := tx.Exec(`UPDATE accounts SET recovery_salt = ?, recovery_hash = ?, updated_at = ? WHERE id = ?`,
			recSalt, recHash, nowMs, p.AccountID,
		); err != nil {
			return nil, err
		}
	}

	if err := keyring.UpsertWrapTx(tx, nowMs, w); err != nil {
		return nil, err
	}
	if err := security.WriteAuditTx(tx, nowMs, security.AuditEntry{
		ActorType:  "account",
		ActorID:    p.AccountID,
		AccountID:  p.AccountID,
		Action:     "keyring.wrap_upserted",
		TargetType: wt,
		TargetID:   subjectID,
		IP:         strings.TrimSpace(ip),
		Detail:     map[string]any{"key_epoch": w.KeyEpoch},
	}); err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}

	wraps, err := keyring.ListWraps(s.store, p.AccountID, []string{wt}, subjectID)
	if err != nil {
		return nil, err
	}
	if len(wraps) == 0 {
		return &w, nil
	}
	out := wraps[0]
	return &out, nil
}

func (s *Service) Profile(id string) (Profile, error) {
	var p Profile
	err := s.store.ReadDB().QueryRow("SELECT id,username,COALESCE(NULLIF(nickname,''),username),avatar FROM accounts WHERE id=?", id).Scan(&p.ID, &p.Username, &p.Nickname, &p.Avatar)
	return p, err
}

func (s *Service) buildAuthResult(rawToken, tokenID string, expiresAt int64, id, devID string, mustChange bool) (*AuthResult, error) {
	profile, err := s.Profile(id)
	if err != nil {
		return nil, err
	}
	p := &Principal{TokenID: tokenID, AccountID: id, DeviceID: devID, Nickname: profile.Nickname, ExpiresAt: expiresAt}
	if err := s.store.ReadDB().QueryRow("SELECT device_class FROM devices WHERE id=? AND account_id=?", devID, id).Scan(&p.DeviceClass); err != nil {
		return nil, err
	}
	wraps, err := s.ListMyKeyWraps(p)
	if err != nil {
		return nil, err
	}
	return &AuthResult{AccessToken: rawToken, TokenID: tokenID, ExpiresAt: expiresAt, MustChangePassword: mustChange, Account: profile, Principal: p, KeyWraps: wraps}, nil
}
func isUniqueErr(err error) bool {
	if err == nil {
		return false
	}
	return strings.Contains(strings.ToLower(err.Error()), "unique")
}
