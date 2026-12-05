package crashes

import (
	"bytes"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

type envelopeHeader struct {
	EventID string `json:"event_id"`
	SentAt  string `json:"sent_at"`
	DSN     string `json:"dsn"`
}

type envelopeItemHeader struct {
	Type        string `json:"type"`
	Length      *int   `json:"length"`
	Filename    string `json:"filename"`
	ContentType string `json:"content_type"`
}

type EnvelopeResult struct {
	Header      envelopeHeader
	EventJSON   []byte
	Attachments []AttachmentSummary
	ItemTypes   []string
}

// ParseSentryAuthKey extracts sentry_key from X-Sentry-Auth, Authorization: Sentry ..., or ?sentry_key=.
func ParseSentryAuthKey(r *http.Request) string {
	for _, hdr := range []string{r.Header.Get("X-Sentry-Auth"), r.Header.Get("Authorization")} {
		trimmed := strings.TrimSpace(hdr)
		if trimmed == "" {
			continue
		}
		if key := extractKeyFromSentryHeader(trimmed); key != "" {
			return key
		}
	}
	if q := strings.TrimSpace(r.URL.Query().Get("sentry_key")); q != "" {
		return q
	}
	return ""
}

func extractKeyFromSentryHeader(hdr string) string {
	lower := strings.ToLower(hdr)
	if !strings.HasPrefix(lower, "sentry ") && !strings.Contains(lower, "sentry_key=") {
		return ""
	}
	rest := hdr
	if strings.HasPrefix(lower, "sentry ") {
		rest = hdr[7:]
	}
	for _, part := range strings.Split(rest, ",") {
		kv := strings.SplitN(strings.TrimSpace(part), "=", 2)
		if len(kv) == 2 && strings.EqualFold(strings.TrimSpace(kv[0]), "sentry_key") {
			val := strings.Trim(strings.TrimSpace(kv[1]), `"'`)
			if val != "" {
				return val
			}
		}
	}
	return ""
}

// ParseEnvelope parses Sentry's newline-delimited envelope framing.
func ParseEnvelope(raw []byte) (EnvelopeResult, error) {
	var out EnvelopeResult
	trimmed := bytes.TrimSpace(raw)
	if len(trimmed) == 0 {
		return out, fmt.Errorf("%w: empty body", ErrInvalidEnvelope)
	}

	pos := 0
	hdrLine, nextPos, ok := readLine(raw, pos)
	if !ok {
		return out, fmt.Errorf("%w: missing envelope header", ErrInvalidEnvelope)
	}
	hdrLine = bytes.TrimSpace(hdrLine)
	if err := json.Unmarshal(hdrLine, &out.Header); err != nil {
		return out, fmt.Errorf("%w: invalid envelope header JSON: %v", ErrInvalidEnvelope, err)
	}
	pos = nextPos

	for pos < len(raw) {
		// Skip empty separator newlines
		for pos < len(raw) && (raw[pos] == '\n' || raw[pos] == '\r') {
			pos++
		}
		if pos >= len(raw) {
			break
		}

		itemHdrLine, afterHdr, ok := readLine(raw, pos)
		if !ok {
			break
		}
		itemHdrLine = bytes.TrimSpace(itemHdrLine)
		if len(itemHdrLine) == 0 {
			pos = afterHdr
			continue
		}
		var itemHdr envelopeItemHeader
		if err := json.Unmarshal(itemHdrLine, &itemHdr); err != nil {
			return out, fmt.Errorf("%w: invalid item header JSON: %v", ErrInvalidEnvelope, err)
		}
		pos = afterHdr

		var payload []byte
		if itemHdr.Length != nil {
			n := *itemHdr.Length
			if n < 0 || pos+n > len(raw) {
				return out, fmt.Errorf("%w: item length %d exceeds remaining %d bytes", ErrInvalidEnvelope, n, len(raw)-pos)
			}
			payload = raw[pos : pos+n]
			pos += n
			if pos < len(raw) && raw[pos] == '\r' {
				pos++
			}
			if pos < len(raw) && raw[pos] == '\n' {
				pos++
			}
		} else {
			line, afterPayload, _ := readLine(raw, pos)
			payload = bytes.TrimSuffix(line, []byte{'\r'})
			pos = afterPayload
		}

		itemType := strings.ToLower(strings.TrimSpace(itemHdr.Type))
		if itemType != "" {
			out.ItemTypes = append(out.ItemTypes, itemType)
		}
		switch itemType {
		case "event":
			if len(out.EventJSON) == 0 && len(bytes.TrimSpace(payload)) > 0 {
				out.EventJSON = append([]byte(nil), payload...)
			}
		case "attachment":
			name := strings.TrimSpace(itemHdr.Filename)
			if name == "" {
				name = "attachment.bin"
			}
			out.Attachments = append(out.Attachments, AttachmentSummary{
				Filename:    truncateRunes(name, 160),
				ContentType: truncateRunes(strings.TrimSpace(itemHdr.ContentType), 120),
				SizeBytes:   len(payload),
			})
		}
	}

	return out, nil
}

func readLine(data []byte, start int) (line []byte, next int, ok bool) {
	if start >= len(data) {
		return nil, start, false
	}
	idx := bytes.IndexByte(data[start:], '\n')
	if idx < 0 {
		return bytes.TrimSuffix(data[start:], []byte{'\r'}), len(data), true
	}
	end := start + idx
	return bytes.TrimSuffix(data[start:end], []byte{'\r'}), end + 1, true
}

func randomHex16Bytes() string {
	buf := make([]byte, 16)
	_, _ = rand.Read(buf)
	return hex.EncodeToString(buf)
}

func NormalizeEventID(raw string) string {
	clean := strings.ToLower(strings.ReplaceAll(strings.TrimSpace(raw), "-", ""))
	if len(clean) == 32 && isHex(clean) {
		return clean
	}
	if len(clean) > 0 && len(clean) <= 64 {
		return clean
	}
	return randomHex16Bytes()
}

func isHex(s string) bool {
	for i := 0; i < len(s); i++ {
		c := s[i]
		if !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')) {
			return false
		}
	}
	return len(s) > 0
}

// ParseEventJSON decodes a Sentry event JSON payload into a normalized ParsedEvent.
func ParseEventJSON(eventJSON []byte, fallbackEventID string, now time.Time) (*ParsedEvent, error) {
	var raw map[string]any
	dec := json.NewDecoder(bytes.NewReader(eventJSON))
	dec.UseNumber()
	if err := dec.Decode(&raw); err != nil {
		return nil, fmt.Errorf("%w: invalid event JSON: %v", ErrInvalidEnvelope, err)
	}
	if raw == nil {
		return nil, fmt.Errorf("%w: empty event JSON object", ErrInvalidEnvelope)
	}

	ev := &ParsedEvent{
		Tags:     make(map[string]string),
		Contexts: make(map[string]any),
	}

	rawEventID := strField(raw, "event_id")
	if rawEventID == "" {
		rawEventID = fallbackEventID
	}
	ev.EventID = NormalizeEventID(rawEventID)
	ev.Level = strings.ToLower(firstNonEmpty(strField(raw, "level"), "error"))
	ev.SDKPlatform = strings.ToLower(strField(raw, "platform"))
	ev.Release = truncateRunes(strField(raw, "release"), 160)
	ev.Dist = truncateRunes(strField(raw, "dist"), 120)
	ev.Environment = truncateRunes(strField(raw, "environment"), 64)
	ev.Culprit = truncateRunes(strField(raw, "culprit"), 240)
	ev.OccurredAt = parseTimestampMs(raw["timestamp"], now.UnixMilli())

	// Tags: map[string]any or [["k","v"], ...]
	parseTagsInto(raw["tags"], ev.Tags)

	// Contexts
	if ctxMap, ok := asMap(raw["contexts"]); ok {
		ev.Contexts = ctxMap
	}

	// OS / Device / App extraction
	osName := ""
	osVer := ""
	if osCtx, ok := asMap(ev.Contexts["os"]); ok {
		osName = strField(osCtx, "name")
		osVer = strings.TrimSpace(strings.TrimSpace(osName) + " " + strings.TrimSpace(strField(osCtx, "version")))
		if build := strField(osCtx, "build"); build != "" && !strings.Contains(osVer, build) {
			osVer = strings.TrimSpace(osVer + " (" + build + ")")
		}
	}
	if osName == "" {
		osName = ev.Tags["os.name"]
	}
	if osVer == "" {
		osVer = ev.Tags["os"]
	}
	ev.OSVersion = truncateRunes(osVer, 160)

	if devCtx, ok := asMap(ev.Contexts["device"]); ok {
		brand := strField(devCtx, "brand")
		model := strField(devCtx, "model")
		name := strField(devCtx, "name")
		switch {
		case brand != "" && model != "" && !strings.Contains(strings.ToLower(model), strings.ToLower(brand)):
			ev.DeviceName = brand + " " + model
		case model != "":
			ev.DeviceName = model
		case name != "":
			ev.DeviceName = name
		default:
			ev.DeviceName = strField(devCtx, "family")
		}
	}
	if ev.DeviceName == "" {
		ev.DeviceName = firstNonEmpty(ev.Tags["device"], ev.Tags["device.model"])
	}
	ev.DeviceName = truncateRunes(ev.DeviceName, 160)

	if appCtx, ok := asMap(ev.Contexts["app"]); ok {
		ver := strField(appCtx, "app_version")
		build := strField(appCtx, "app_build")
		if ver != "" && build != "" {
			ev.AppVersion = ver + "+" + build
		} else if ver != "" {
			ev.AppVersion = ver
		}
	}
	if ev.AppVersion == "" && ev.Release != "" {
		if idx := strings.LastIndex(ev.Release, "@"); idx >= 0 && idx+1 < len(ev.Release) {
			ev.AppVersion = ev.Release[idx+1:]
		} else {
			ev.AppVersion = ev.Release
		}
	}
	ev.AppVersion = truncateRunes(ev.AppVersion, 120)

	ev.Platform = normalizeClientPlatform(osName, ev.Dist, ev.SDKPlatform)
	ev.IsTV = detectIsTV(ev.Tags, ev.Contexts, ev.DeviceName)

	// Exceptions
	if excWrap, ok := asMap(raw["exception"]); ok {
		if vals, ok := excWrap["values"].([]any); ok {
			for _, item := range vals {
				if m, ok := asMap(item); ok {
					ev.Exceptions = append(ev.Exceptions, parseException(m))
				}
			}
		}
	}

	// Threads
	if thrWrap, ok := asMap(raw["threads"]); ok {
		if vals, ok := thrWrap["values"].([]any); ok {
			for _, item := range vals {
				if m, ok := asMap(item); ok {
					ev.Threads = append(ev.Threads, parseThread(m))
				}
			}
		}
	}

	// Breadcrumbs
	parseBreadcrumbsInto(raw["breadcrumbs"], &ev.Breadcrumbs, ev.OccurredAt)

	// Debug images
	if dm, ok := asMap(raw["debug_meta"]); ok {
		if imgs, ok := dm["images"].([]any); ok {
			for _, item := range imgs {
				if m, ok := asMap(item); ok {
					img := DebugImage{
						Type:      strings.ToLower(strField(m, "type")),
						DebugID:   NormalizeDebugID(strField(m, "debug_id")),
						CodeID:    NormalizeCodeID(strField(m, "code_id")),
						CodeFile:  strField(m, "code_file"),
						ImageAddr: strField(m, "image_addr"),
						ImageSize: uint64Field(m, "image_size"),
						Arch:      strings.ToLower(strField(m, "arch")),
					}
					ev.DebugImages = append(ev.DebugImages, img)
				}
			}
		}
	}

	// Message fallback
	msgText := extractMessage(raw)

	// Handled / Native classification
	ev.Handled = inferHandled(ev.Exceptions)
	ev.IsNative = inferIsNative(ev)

	// Title / Subtitle / Culprit
	ev.Title, ev.Subtitle = deriveTitleAndSubtitle(ev, msgText)
	if ev.Culprit == "" {
		ev.Culprit = DeriveCulprit(ev)
	}

	// Explicit Sentry fingerprint override (if not just "{{ default }}")
	var explicitFP []string
	if fpRaw, ok := raw["fingerprint"].([]any); ok {
		for _, f := range fpRaw {
			if s, ok := f.(string); ok && strings.TrimSpace(s) != "" && s != "{{ default }}" {
				explicitFP = append(explicitFP, s)
			}
		}
	}
	ev.ExplicitFingerprint = explicitFP
	ev.Fingerprint = ComputeFingerprint(ev, explicitFP)

	return ev, nil
}

func parseTagsInto(raw any, dst map[string]string) {
	if raw == nil {
		return
	}
	switch v := raw.(type) {
	case map[string]any:
		for k, val := range v {
			s := anyToString(val)
			if k != "" && s != "" {
				dst[k] = s
			}
		}
	case []any:
		for _, pair := range v {
			if arr, ok := pair.([]any); ok && len(arr) >= 2 {
				k := anyToString(arr[0])
				val := anyToString(arr[1])
				if k != "" && val != "" {
					dst[k] = val
				}
			}
		}
	}
}

func parseException(m map[string]any) ParsedException {
	ex := ParsedException{
		Type:   firstNonEmpty(strField(m, "type"), "Exception"),
		Value:  strField(m, "value"),
		Module: strField(m, "module"),
	}
	if mech, ok := asMap(m["mechanism"]); ok {
		ex.MechanismType = strField(mech, "type")
		if b, ok := mech["handled"].(bool); ok {
			ex.Handled = &b
		}
	}
	if st, ok := asMap(m["stacktrace"]); ok {
		ex.Frames = parseFrames(st["frames"])
	}
	return ex
}

func parseThread(m map[string]any) ParsedThread {
	th := ParsedThread{
		ID:      anyToString(m["id"]),
		Name:    strField(m, "name"),
		Crashed: boolField(m, "crashed"),
		Current: boolField(m, "current"),
	}
	if st, ok := asMap(m["stacktrace"]); ok {
		th.Frames = parseFrames(st["frames"])
	}
	return th
}

func parseFrames(raw any) []StackFrame {
	arr, ok := raw.([]any)
	if !ok || len(arr) == 0 {
		return nil
	}
	frames := make([]StackFrame, 0, len(arr))
	for _, item := range arr {
		m, ok := asMap(item)
		if !ok {
			continue
		}
		f := StackFrame{
			Function:        strField(m, "function"),
			RawFunction:     strField(m, "raw_function"),
			Filename:        strField(m, "filename"),
			AbsPath:         strField(m, "abs_path"),
			Module:          strField(m, "module"),
			Package:         strField(m, "package"),
			Platform:        strings.ToLower(strField(m, "platform")),
			LineNo:          intField(m, "lineno"),
			ColNo:           intField(m, "colno"),
			InApp:           boolField(m, "in_app"),
			InstructionAddr: strField(m, "instruction_addr"),
			ImageAddr:       strField(m, "image_addr"),
			AddrMode:        strField(m, "addr_mode"),
		}
		if f.Function != "" && f.Function != "<unknown>" && f.Filename != "" && f.LineNo > 0 {
			f.Symbolicated = true
		}
		frames = append(frames, f)
	}
	return frames
}

func parseBreadcrumbsInto(raw any, dst *[]ParsedBreadcrumb, fallbackTs int64) {
	if raw == nil {
		return
	}
	var arr []any
	switch v := raw.(type) {
	case map[string]any:
		if vals, ok := v["values"].([]any); ok {
			arr = vals
		}
	case []any:
		arr = v
	}
	if len(arr) == 0 {
		return
	}
	// Keep up to the last 200 breadcrumbs
	if len(arr) > 200 {
		arr = arr[len(arr)-200:]
	}
	for _, item := range arr {
		m, ok := asMap(item)
		if !ok {
			continue
		}
		b := ParsedBreadcrumb{
			Timestamp: parseTimestampMs(m["timestamp"], fallbackTs),
			Type:      strField(m, "type"),
			Category:  strField(m, "category"),
			Level:     strings.ToLower(strField(m, "level")),
			Message:   strField(m, "message"),
		}
		if d, ok := asMap(m["data"]); ok {
			b.Data = d
		}
		*dst = append(*dst, b)
	}
}

func extractMessage(raw map[string]any) string {
	if msg := strField(raw, "message"); msg != "" {
		return msg
	}
	if le, ok := asMap(raw["logentry"]); ok {
		return firstNonEmpty(strField(le, "formatted"), strField(le, "message"))
	}
	if msgMap, ok := asMap(raw["message"]); ok {
		return firstNonEmpty(strField(msgMap, "formatted"), strField(msgMap, "message"))
	}
	return ""
}

func normalizeClientPlatform(osName, dist, sdkPlatform string) string {
	for _, candidate := range []string{osName, dist, sdkPlatform} {
		lower := strings.ToLower(strings.TrimSpace(candidate))
		if lower == "" {
			continue
		}
		switch {
		case strings.Contains(lower, "android"):
			return "android"
		case strings.Contains(lower, "windows"):
			return "windows"
		case strings.Contains(lower, "macos") || strings.Contains(lower, "mac os") || strings.Contains(lower, "darwin"):
			return "macos"
		case strings.Contains(lower, "ios") || strings.Contains(lower, "ipados") || strings.Contains(lower, "tvos"):
			return "ios"
		case strings.Contains(lower, "linux"):
			return "linux"
		}
	}
	return "unknown"
}

func detectIsTV(tags map[string]string, contexts map[string]any, deviceName string) bool {
	for _, k := range []string{"is_tv", "device.tv", "tv"} {
		if strings.EqualFold(tags[k], "true") || tags[k] == "1" {
			return true
		}
	}
	if devCtx, ok := asMap(contexts["device"]); ok {
		if dt := strings.ToLower(strField(devCtx, "device_type")); strings.Contains(dt, "tv") {
			return true
		}
	}
	lowerDev := strings.ToLower(deviceName)
	return strings.Contains(lowerDev, "android tv") || strings.Contains(lowerDev, "tv box")
}

func inferHandled(exceptions []ParsedException) bool {
	if len(exceptions) == 0 {
		return false
	}
	for _, ex := range exceptions {
		if ex.Handled != nil && !*ex.Handled {
			return false
		}
	}
	for _, ex := range exceptions {
		if ex.Handled != nil && *ex.Handled {
			return true
		}
	}
	return false
}

func inferIsNative(ev *ParsedEvent) bool {
	switch ev.SDKPlatform {
	case "native", "c", "cocoa", "java":
		return true
	}
	if reason := strings.ToLower(ev.Tags["android_exit.reason"]); reason != "" {
		switch reason {
		case "native_crash", "crash", "anr", "low_memory", "signal":
			return true
		}
	}
	for _, ex := range ev.Exceptions {
		switch strings.ToLower(ex.MechanismType) {
		case "signalhandler", "minidump", "seh", "mach", "anr", "appexitinfo", "uncaughtexceptionhandler":
			return true
		}
		for _, f := range ex.Frames {
			if f.Platform == "native" || f.Platform == "c" {
				return true
			}
		}
	}
	for _, th := range ev.Threads {
		if th.Crashed {
			for _, f := range th.Frames {
				if f.Platform == "native" || f.Platform == "c" || f.InstructionAddr != "" {
					return true
				}
			}
		}
	}
	return false
}

func deriveTitleAndSubtitle(ev *ParsedEvent, msgText string) (string, string) {
	if len(ev.Exceptions) > 0 {
		ex := ev.Exceptions[len(ev.Exceptions)-1]
		title := strings.TrimSpace(ex.Type)
		if title == "" {
			title = "Exception"
		}
		sub := strings.TrimSpace(ex.Value)
		if sub == "" {
			sub = strings.TrimSpace(msgText)
		}
		return truncateRunes(title, 200), truncateRunes(sub, 400)
	}
	if msg := strings.TrimSpace(msgText); msg != "" {
		firstLine := msg
		if idx := strings.IndexByte(firstLine, '\n'); idx >= 0 {
			firstLine = strings.TrimSpace(firstLine[:idx])
		}
		return truncateRunes(firstLine, 200), truncateRunes(msg, 400)
	}
	if len(ev.Threads) > 0 {
		for _, th := range ev.Threads {
			if th.Crashed {
				title := "Native Crash"
				if th.Name != "" {
					title = "Native Crash (" + th.Name + ")"
				}
				return truncateRunes(title, 200), truncateRunes(ev.Culprit, 400)
			}
		}
	}
	return "Crash Event (" + ev.Platform + ")", ""
}

// DeriveCulprit finds the topmost relevant frame location across exceptions or crashed threads.
func DeriveCulprit(ev *ParsedEvent) string {
	var candidates []StackFrame
	for i := len(ev.Exceptions) - 1; i >= 0; i-- {
		if len(ev.Exceptions[i].Frames) > 0 {
			candidates = ev.Exceptions[i].Frames
			break
		}
	}
	if len(candidates) == 0 {
		for _, th := range ev.Threads {
			if th.Crashed && len(th.Frames) > 0 {
				candidates = th.Frames
				break
			}
		}
	}
	if len(candidates) == 0 {
		return ""
	}
	// Sentry frames are ordered oldest -> newest (topmost crash frame is last).
	for i := len(candidates) - 1; i >= 0; i-- {
		if candidates[i].InApp {
			if desc := formatFrameLocation(candidates[i]); desc != "" {
				return truncateRunes(desc, 240)
			}
		}
	}
	for i := len(candidates) - 1; i >= 0; i-- {
		if desc := formatFrameLocation(candidates[i]); desc != "" {
			return truncateRunes(desc, 240)
		}
	}
	return ""
}

func formatFrameLocation(f StackFrame) string {
	loc := firstNonEmpty(f.Filename, f.Module, f.Package)
	if f.LineNo > 0 && loc != "" {
		loc = fmt.Sprintf("%s:%d", loc, f.LineNo)
	}
	fn := firstNonEmpty(f.Function, f.RawFunction)
	if fn != "" && fn != "<unknown>" && loc != "" {
		return fn + " (" + loc + ")"
	}
	if fn != "" && fn != "<unknown>" {
		return fn
	}
	if loc != "" && f.InstructionAddr != "" {
		return loc + " @ " + f.InstructionAddr
	}
	return firstNonEmpty(loc, f.InstructionAddr)
}

// ComputeFingerprint derives a stable 16-hex-char grouping fingerprint for an event.
func ComputeFingerprint(ev *ParsedEvent, explicit []string) string {
	h := sha256.New()
	if len(explicit) > 0 {
		_, _ = fmt.Fprintf(h, "explicit|%s|%s", ev.Platform, strings.Join(explicit, "|"))
		return hex.EncodeToString(h.Sum(nil))[:16]
	}

	_, _ = fmt.Fprintf(h, "%s|%s|", ev.Platform, ev.Title)
	var frames []StackFrame
	if len(ev.Exceptions) > 0 {
		frames = ev.Exceptions[len(ev.Exceptions)-1].Frames
	} else {
		for _, th := range ev.Threads {
			if th.Crashed {
				frames = th.Frames
				break
			}
		}
	}

	added := 0
	for i := len(frames) - 1; i >= 0 && added < 3; i-- {
		f := frames[i]
		if !f.InApp && added == 0 && hasAnyInApp(frames) {
			continue
		}
		if f.Function != "" && f.Function != "<unknown>" {
			_, _ = fmt.Fprintf(h, "%s:%s:%d|", f.Function, f.Filename, f.LineNo)
			added++
		} else if f.InstructionAddr != "" {
			_, _ = fmt.Fprintf(h, "%s:%s|", f.Package, f.InstructionAddr)
			added++
		}
	}
	if added == 0 {
		_, _ = fmt.Fprint(h, truncateRunes(ev.Subtitle, 100))
	}
	return hex.EncodeToString(h.Sum(nil))[:16]
}

func hasAnyInApp(frames []StackFrame) bool {
	for _, f := range frames {
		if f.InApp {
			return true
		}
	}
	return false
}

func NormalizeDebugID(raw string) string {
	clean := strings.ToLower(strings.ReplaceAll(strings.TrimSpace(raw), "-", ""))
	if len(clean) >= 32 && isHex(clean[:32]) {
		return clean[:32]
	}
	return clean
}

func NormalizeCodeID(raw string) string {
	return strings.ToLower(strings.ReplaceAll(strings.TrimSpace(raw), "-", ""))
}

func parseTimestampMs(v any, fallback int64) int64 {
	if v == nil {
		return fallback
	}
	switch t := v.(type) {
	case json.Number:
		if f, err := t.Float64(); err == nil && !math.IsNaN(f) && f > 0 {
			if f > 1e12 {
				return int64(f)
			}
			return int64(f * 1000)
		}
	case float64:
		if !math.IsNaN(t) && t > 0 {
			if t > 1e12 {
				return int64(t)
			}
			return int64(t * 1000)
		}
	case int64:
		if t > 0 {
			if t > 1e12 {
				return t
			}
			return t * 1000
		}
	case string:
		trimmed := strings.TrimSpace(t)
		if trimmed == "" {
			return fallback
		}
		for _, layout := range []string{time.RFC3339Nano, time.RFC3339, "2006-01-02T15:04:05.999999", "2006-01-02T15:04:05"} {
			if parsed, err := time.Parse(layout, trimmed); err == nil {
				return parsed.UnixMilli()
			}
		}
		if f, err := strconv.ParseFloat(trimmed, 64); err == nil && f > 0 {
			if f > 1e12 {
				return int64(f)
			}
			return int64(f * 1000)
		}
	}
	return fallback
}

func asMap(v any) (map[string]any, bool) {
	if v == nil {
		return nil, false
	}
	m, ok := v.(map[string]any)
	return m, ok
}

func strField(m map[string]any, key string) string {
	if m == nil {
		return ""
	}
	v, ok := m[key]
	if !ok || v == nil {
		return ""
	}
	return strings.TrimSpace(anyToString(v))
}

func anyToString(v any) string {
	switch t := v.(type) {
	case string:
		return t
	case json.Number:
		return t.String()
	case float64:
		return strconv.FormatFloat(t, 'f', -1, 64)
	case int64:
		return strconv.FormatInt(t, 10)
	case int:
		return strconv.Itoa(t)
	case bool:
		return strconv.FormatBool(t)
	default:
		return ""
	}
}

func boolField(m map[string]any, key string) bool {
	if m == nil {
		return false
	}
	b, _ := m[key].(bool)
	return b
}

func intField(m map[string]any, key string) int {
	if m == nil {
		return 0
	}
	switch t := m[key].(type) {
	case json.Number:
		v, _ := t.Int64()
		return int(v)
	case float64:
		return int(t)
	case int:
		return t
	case int64:
		return int(t)
	default:
		return 0
	}
}

func uint64Field(m map[string]any, key string) uint64 {
	if m == nil {
		return 0
	}
	switch t := m[key].(type) {
	case json.Number:
		if v, err := strconv.ParseUint(t.String(), 10, 64); err == nil {
			return v
		}
	case float64:
		if t > 0 {
			return uint64(t)
		}
	case string:
		if v, ok := parseHexUint64(t); ok {
			return v
		}
		if v, err := strconv.ParseUint(strings.TrimSpace(t), 10, 64); err == nil {
			return v
		}
	}
	return 0
}

func parseHexUint64(raw string) (uint64, bool) {
	s := strings.TrimSpace(strings.ToLower(raw))
	s = strings.TrimPrefix(s, "0x")
	if s == "" {
		return 0, false
	}
	v, err := strconv.ParseUint(s, 16, 64)
	if err != nil {
		return 0, false
	}
	return v, true
}

func firstNonEmpty(vals ...string) string {
	for _, v := range vals {
		if strings.TrimSpace(v) != "" {
			return v
		}
	}
	return ""
}

func truncateRunes(s string, maxRunes int) string {
	if maxRunes <= 0 || s == "" {
		return ""
	}
	if utf8.RuneCountInString(s) <= maxRunes {
		return s
	}
	var b strings.Builder
	b.Grow(maxRunes)
	count := 0
	for _, r := range s {
		if count >= maxRunes {
			break
		}
		b.WriteRune(r)
		count++
	}
	return b.String()
}
