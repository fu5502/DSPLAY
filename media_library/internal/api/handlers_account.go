package api

import (
	"net/http"
	"strings"

	"io.github.fu5502/media_library/internal/account"
)

type recoveryWrapBody struct {
	Username     string `json:"username"`
	RecoveryCode string `json:"recovery_code"`
}

type deleteAccountBody struct {
	Password string `json:"password"`
}

type pollQrBody struct {
	PollSecret string `json:"poll_secret"`
}

type upsertKeyWrapBody struct {
	account.KeyWrapInput
	TargetSubjectID string `json:"target_subject_id,omitempty"`
	RecoveryCode    string `json:"recovery_code,omitempty"`
}

func writeAuthResult(w http.ResponseWriter, r *http.Request, res *account.AuthResult) {
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, http.StatusOK, struct {
		Code int `json:"code"`
		*account.AuthResult
	}{
		Code:       0,
		AuthResult: res,
	})
}

func (s *Server) handleUserRegister(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var req account.RegisterRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	res, err := s.Acc.Register(req, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeAuthResult(w, r, res)
}

func (s *Server) handleUserLogin(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var req account.LoginRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	res, err := s.Acc.Login(req, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeAuthResult(w, r, res)
}

func (s *Server) handleUserLogout(w http.ResponseWriter, r *http.Request) {
	if err := s.Acc.Logout(bearerToken(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleUserMe(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	profile, err := s.Acc.Profile(p.AccountID)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":      0,
		"principal": p,
		"account":   profile,
	})
}

func (s *Server) handleUserChangePassword(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	var req account.ChangePasswordRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	if err := s.Acc.ChangeAccountPassword(p, req, s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleUserRecoveryWrap(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var body recoveryWrapBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	wrap, err := s.Acc.GetRecoveryWrap(body.Username, body.RecoveryCode, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":     0,
		"key_wrap": wrap,
	})
}

func (s *Server) handleUserRecoveryReset(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var req account.RecoverPasswordRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	if err := s.Acc.RecoverAccountPassword(req, s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleUserDeleteAccount(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	var body deleteAccountBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	deleteAfter, err := s.Acc.ScheduleSelfDelete(p, body.Password, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":         0,
		"status":       "pending_delete",
		"delete_after": deleteAfter,
	})
}

func (s *Server) handleQrCreate(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var req account.CreateQrRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	res, err := s.Acc.CreateQrSession(req, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, http.StatusOK, struct {
		Code int `json:"code"`
		*account.QrCreateResult
	}{
		Code:           0,
		QrCreateResult: res,
	})
}

func (s *Server) handleQrGetInfo(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	info, err := s.Acc.GetQrSessionInfo(r.PathValue("id"))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, struct {
		Code int `json:"code"`
		*account.QrSessionInfo
	}{
		Code:          0,
		QrSessionInfo: info,
	})
}

func (s *Server) handleQrScan(w http.ResponseWriter, r *http.Request) {
	var req struct {
		PublicKey string `json:"ephemeral_pubkey"`
	}
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, 400, "invalid_input", "invalid JSON payload")
		return
	}
	if err := s.Acc.ScanQrSession(UserPrincipalFromContext(r.Context()), r.PathValue("id"), req.PublicKey); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, 200, map[string]any{"status": "scanned"})
}
func (s *Server) handleQrDecline(w http.ResponseWriter, r *http.Request) {
	if err := s.Acc.DeclineQrSession(UserPrincipalFromContext(r.Context()), r.PathValue("id")); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, 200, map[string]any{"status": "cancelled"})
}
func (s *Server) handleQrCancel(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, 503, "unavailable", "account service unavailable")
		return
	}
	var body pollQrBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, 400, "invalid_input", "invalid JSON payload")
		return
	}
	if err := s.Acc.CancelQrSession(r.PathValue("id"), body.PollSecret); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, 200, map[string]any{"code": 0})
}

func (s *Server) handleQrConfirm(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	var req account.ConfirmQrRequest
	if err := decodeJSON(w, r, &req); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	if err := s.Acc.ConfirmQrSession(p, r.PathValue("id"), req, s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleQrPoll(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	pollSecret := strings.TrimSpace(r.Header.Get("X-QR-Poll-Secret"))
	var body pollQrBody
	if err := decodeOptionalJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	if pollSecret == "" {
		pollSecret = strings.TrimSpace(body.PollSecret)
	}
	res, err := s.Acc.PollQrSession(r.PathValue("id"), pollSecret, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	// Older TV clients only recognize pending/confirmed/expired.
	if res.Status == "scanned" && r.URL.Query().Get("progress") != "1" {
		res.Status = "pending"
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, http.StatusOK, struct {
		Code int `json:"code"`
		*account.QrPollResult
	}{
		Code:         0,
		QrPollResult: res,
	})
}

func (s *Server) handleListKeyWraps(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	wraps, err := s.Acc.ListMyKeyWraps(p)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":      0,
		"key_wraps": wraps,
	})
}

func (s *Server) handleUpsertKeyWrap(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	var body upsertKeyWrapBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	wrap, err := s.Acc.UpsertKeyWrap(p, body.KeyWrapInput, body.TargetSubjectID, body.RecoveryCode, s.clientIP(r))
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":     0,
		"key_wrap": wrap,
	})
}

func (s *Server) handleListDevices(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	devices, err := s.Acc.ListDevices(p)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":    0,
		"devices": devices,
	})
}

func (s *Server) handleAccountOverview(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	ov, err := s.Acc.GetAccountOverview(p)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":     0,
		"overview": ov,
	})
}

func (s *Server) handleRevokeDevice(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	if err := s.Acc.RevokeDevice(p, r.PathValue("id"), s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleListSessions(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	sessions, err := s.Acc.ListSessions(p)
	if err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{
		"code":     0,
		"sessions": sessions,
	})
}

func (s *Server) handleRevokeSession(w http.ResponseWriter, r *http.Request) {
	p := UserPrincipalFromContext(r.Context())
	if err := s.Acc.RevokeSession(p, r.PathValue("id"), s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}
