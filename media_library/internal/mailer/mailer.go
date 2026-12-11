package mailer

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"time"

	"io.github.fu5502/media_library/internal/applog"
)

const defaultEndpoint = "https://api.resend.com/emails"

// Mailer sends transactional email through the Resend HTTP API. It is disabled
// when no API key is configured, so deployments without email keep working.
type Mailer struct {
	apiKey   string
	from     string
	endpoint string
	client   *http.Client
}

// NewFromEnv builds a mailer from LIBRARY_MAIL_RESEND_API_KEY and
// LIBRARY_MAIL_FROM. A missing key returns a disabled mailer instead of nil.
func NewFromEnv() *Mailer {
	endpoint := strings.TrimSpace(os.Getenv("LIBRARY_MAIL_ENDPOINT"))
	if endpoint == "" {
		endpoint = defaultEndpoint
	}
	return &Mailer{
		apiKey:   strings.TrimSpace(os.Getenv("LIBRARY_MAIL_RESEND_API_KEY")),
		from:     strings.TrimSpace(os.Getenv("LIBRARY_MAIL_FROM")),
		endpoint: endpoint,
		client:   &http.Client{Timeout: 15 * time.Second},
	}
}

// Enabled reports whether an API key and a from address are configured.
func (m *Mailer) Enabled() bool {
	return m != nil && m.apiKey != "" && m.from != ""
}

// FromAddress reports the configured sender, for startup logging.
func (m *Mailer) FromAddress() string {
	if m == nil {
		return ""
	}
	return m.from
}

// Send delivers a plain-text transactional email. HTML is generated from the
// text so every client renders the same content.
func (m *Mailer) Send(ctx context.Context, to, subject, text string) error {
	if !m.Enabled() {
		return fmt.Errorf("mailer is not configured")
	}
	payload := map[string]any{
		"from":    m.from,
		"to":      []string{to},
		"subject": subject,
		"text":    text,
		"html":    textToHTML(text),
	}
	body, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, m.endpoint, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+m.apiKey)
	req.Header.Set("Content-Type", "application/json")
	resp, err := m.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		_, _ = io.Copy(io.Discard, resp.Body)
		return nil
	}
	raw, _ := io.ReadAll(io.LimitReader(resp.Body, 4*1024))
	applog.Warnf("mail", "发送邮件失败 HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(raw)))
	return fmt.Errorf("mailer returned HTTP %d", resp.StatusCode)
}

func textToHTML(text string) string {
	escaped := strings.NewReplacer(
		"&", "&amp;",
		"<", "&lt;",
		">", "&gt;",
	).Replace(text)
	escaped = strings.ReplaceAll(escaped, "\n", "<br>")
	return "<div style=\"font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;font-size:15px;line-height:1.7;color:#1f2328\">" + escaped + "</div>"
}
