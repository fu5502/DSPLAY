package api

import (
	"net/http"
)

type emailCodeBody struct {
	Code string `json:"code"`
}

type forgotPasswordBody struct {
	Email string `json:"email"`
}

type resetPasswordBody struct {
	Email       string `json:"email"`
	Code        string `json:"code"`
	NewPassword string `json:"new_password"`
}

func (s *Server) handleUserSendEmailCode(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	p := UserPrincipalFromContext(r.Context())
	if err := s.Acc.SendEmailVerificationCode(p); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleUserVerifyEmail(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var body emailCodeBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	p := UserPrincipalFromContext(r.Context())
	if err := s.Acc.VerifyEmailCode(p, body.Code); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0, "email_verified": true})
}

func (s *Server) handleUserForgotPassword(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var body forgotPasswordBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	if !s.Acc.MailEnabled() {
		writeErrCode(w, r, http.StatusServiceUnavailable, "email_unavailable", "email delivery is not configured")
		return
	}
	if err := s.Acc.RequestPasswordReset(body.Email, s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}

func (s *Server) handleUserResetPassword(w http.ResponseWriter, r *http.Request) {
	if s.Acc == nil {
		writeErrCode(w, r, http.StatusServiceUnavailable, "unavailable", "account service unavailable")
		return
	}
	var body resetPasswordBody
	if err := decodeJSON(w, r, &body); err != nil {
		writeErrCode(w, r, http.StatusBadRequest, "invalid_input", "invalid JSON payload")
		return
	}
	if !s.Acc.MailEnabled() {
		writeErrCode(w, r, http.StatusServiceUnavailable, "email_unavailable", "email delivery is not configured")
		return
	}
	if err := s.Acc.ResetPasswordWithCode(body.Email, body.Code, body.NewPassword, s.clientIP(r)); err != nil {
		writeMappedError(w, r, err)
		return
	}
	writeJSON(w, r, http.StatusOK, map[string]any{"code": 0})
}
