package crashes

import "errors"

const (
	MaxEnvelopeCompressedBytes = 2 * 1024 * 1024
	MaxEnvelopeBytes           = 4 * 1024 * 1024
	MaxSymbolFileBytes         = 64 * 1024 * 1024
	MaxRetainedEvents          = 5000
	RetentionDays              = 30
	DefaultProjectID           = "1"
)

var (
	ErrPayloadTooLarge = errors.New("crash payload exceeds maximum allowed size")
	ErrInvalidEnvelope = errors.New("invalid sentry envelope payload")
	ErrSymbolTooLarge  = errors.New("symbol file exceeds maximum allowed size")
)

type StackFrame struct {
	Function        string `json:"function,omitempty"`
	RawFunction     string `json:"raw_function,omitempty"`
	Filename        string `json:"filename,omitempty"`
	AbsPath         string `json:"abs_path,omitempty"`
	Module          string `json:"module,omitempty"`
	Package         string `json:"package,omitempty"`
	Platform        string `json:"platform,omitempty"`
	LineNo          int    `json:"lineno,omitempty"`
	ColNo           int    `json:"colno,omitempty"`
	InApp           bool   `json:"in_app,omitempty"`
	InstructionAddr string `json:"instruction_addr,omitempty"`
	ImageAddr       string `json:"image_addr,omitempty"`
	AddrMode        string `json:"addr_mode,omitempty"`
	Symbolicated    bool   `json:"symbolicated,omitempty"`
}

type ParsedException struct {
	Type          string       `json:"type"`
	Value         string       `json:"value,omitempty"`
	Module        string       `json:"module,omitempty"`
	MechanismType string       `json:"mechanism_type,omitempty"`
	Handled       *bool        `json:"handled,omitempty"`
	Frames        []StackFrame `json:"frames,omitempty"`
}

type ParsedThread struct {
	ID      string       `json:"id,omitempty"`
	Name    string       `json:"name,omitempty"`
	Crashed bool         `json:"crashed,omitempty"`
	Current bool         `json:"current,omitempty"`
	Frames  []StackFrame `json:"frames,omitempty"`
}

type ParsedBreadcrumb struct {
	Timestamp int64          `json:"timestamp,omitempty"`
	Type      string         `json:"type,omitempty"`
	Category  string         `json:"category,omitempty"`
	Level     string         `json:"level,omitempty"`
	Message   string         `json:"message,omitempty"`
	Data      map[string]any `json:"data,omitempty"`
}

type DebugImage struct {
	Type      string `json:"type,omitempty"`
	DebugID   string `json:"debug_id,omitempty"`
	CodeID    string `json:"code_id,omitempty"`
	CodeFile  string `json:"code_file,omitempty"`
	ImageAddr string `json:"image_addr,omitempty"`
	ImageSize uint64 `json:"image_size,omitempty"`
	Arch      string `json:"arch,omitempty"`
}

type AttachmentSummary struct {
	Filename    string `json:"filename"`
	ContentType string `json:"content_type,omitempty"`
	SizeBytes   int    `json:"size_bytes"`
}

type ParsedEvent struct {
	EventID        string              `json:"event_id"`
	Level          string              `json:"level"`
	SDKPlatform    string              `json:"sdk_platform,omitempty"`
	Platform       string              `json:"platform"`
	IsTV           bool                `json:"is_tv"`
	IsNative       bool                `json:"is_native"`
	Handled        bool                `json:"handled"`
	Release        string              `json:"release,omitempty"`
	Dist           string              `json:"dist,omitempty"`
	Environment    string              `json:"environment,omitempty"`
	AppVersion     string              `json:"app_version,omitempty"`
	OSVersion      string              `json:"os_version,omitempty"`
	DeviceName     string              `json:"device_name,omitempty"`
	Title          string              `json:"title"`
	Subtitle       string              `json:"subtitle,omitempty"`
	Culprit        string              `json:"culprit,omitempty"`
	OccurredAt     int64               `json:"occurred_at"`
	Fingerprint    string              `json:"fingerprint"`
	Exceptions     []ParsedException   `json:"exceptions,omitempty"`
	Threads        []ParsedThread      `json:"threads,omitempty"`
	Breadcrumbs    []ParsedBreadcrumb  `json:"breadcrumbs,omitempty"`
	Tags           map[string]string   `json:"tags,omitempty"`
	Contexts       map[string]any      `json:"contexts,omitempty"`
	DebugImages         []DebugImage        `json:"debug_images,omitempty"`
	Attachments         []AttachmentSummary `json:"attachments,omitempty"`
	ExplicitFingerprint []string            `json:"explicit_fingerprint,omitempty"`
	Symbolicated        bool                `json:"symbolicated"`
	SymbolDebugIDs      []string            `json:"symbol_debug_ids,omitempty"`
}

type EventSummary struct {
	ID             string `json:"id"`
	EventID        string `json:"event_id"`
	Fingerprint    string `json:"fingerprint"`
	Level          string `json:"level"`
	SDKPlatform    string `json:"sdk_platform"`
	Platform       string `json:"platform"`
	IsTV           bool   `json:"is_tv"`
	IsNative       bool   `json:"is_native"`
	Handled        bool   `json:"handled"`
	Release        string `json:"release"`
	Dist           string `json:"dist"`
	Environment    string `json:"environment"`
	AppVersion     string `json:"app_version"`
	OSVersion      string `json:"os_version"`
	DeviceName     string `json:"device_name"`
	Title          string `json:"title"`
	Subtitle       string `json:"subtitle"`
	Culprit        string `json:"culprit"`
	ClientIP       string `json:"client_ip"`
	Symbolicated   bool   `json:"symbolicated"`
	SymbolDebugIDs string `json:"symbol_debug_ids"`
	SizeBytes      int    `json:"size_bytes"`
	OccurredAt     int64  `json:"occurred_at"`
	CreatedDate    string `json:"created_date"`
	CreatedAt      int64  `json:"created_at"`
}

type EventDetail struct {
	EventSummary
	Parsed   ParsedEvent `json:"parsed"`
	RawEvent string      `json:"raw_event"`
}

type IssueGroup struct {
	Fingerprint    string `json:"fingerprint"`
	Title          string `json:"title"`
	Subtitle       string `json:"subtitle"`
	Culprit        string `json:"culprit"`
	Level          string `json:"level"`
	Platform       string `json:"platform"`
	IsNative       bool   `json:"is_native"`
	Handled        bool   `json:"handled"`
	Symbolicated   bool   `json:"symbolicated"`
	EventCount     int    `json:"event_count"`
	DeviceCount    int    `json:"device_count"`
	FirstSeenAt    int64  `json:"first_seen_at"`
	LastSeenAt     int64  `json:"last_seen_at"`
	LatestEventID  string `json:"latest_event_id"`
	LatestRelease  string `json:"latest_release"`
	LatestDevice   string `json:"latest_device"`
}

type ListFilter struct {
	Platform    string
	IsTV        *bool
	IsNative    *bool
	Release     string
	Level       string
	Fingerprint string
	DateFrom    string
	DateTo      string
	TZOffsetMin *int
	Keyword     string
	Limit       int
	Offset      int
}

type EventListResult struct {
	Items          []EventSummary `json:"items"`
	Total          int            `json:"total"`
	TotalSizeBytes int64          `json:"total_size_bytes"`
	Platforms      []string       `json:"platforms"`
	Releases       []string       `json:"releases"`
}

type IssueListResult struct {
	Items     []IssueGroup `json:"items"`
	Total     int          `json:"total"`
	Platforms []string     `json:"platforms"`
	Releases  []string     `json:"releases"`
}

type SymbolRecord struct {
	ID        string `json:"id"`
	Release   string `json:"release"`
	Dist      string `json:"dist"`
	Platform  string `json:"platform"`
	Arch      string `json:"arch"`
	Kind      string `json:"kind"`
	DebugID   string `json:"debug_id"`
	CodeID    string `json:"code_id"`
	Filename  string `json:"filename"`
	FilePath  string `json:"-"`
	SHA256    string `json:"sha256"`
	SizeBytes int64  `json:"size_bytes"`
	CreatedAt int64  `json:"created_at"`
}

type SymbolUploadInput struct {
	Release  string
	Dist     string
	Platform string
	Arch     string
	Filename string
	Data     []byte
}

type CrashStats struct {
	TotalEvents        int   `json:"total_events"`
	Events24h          int   `json:"events_24h"`
	TotalIssues        int   `json:"total_issues"`
	NativeEvents       int   `json:"native_events"`
	SymbolicatedEvents int   `json:"symbolicated_events"`
	TotalSymbols       int   `json:"total_symbols"`
	TotalBytes         int64 `json:"total_bytes"`
}

type CrashConfig struct {
	ProjectID        string     `json:"project_id"`
	IngestKey        string     `json:"ingest_key"`
	SymbolTokenSet   bool       `json:"symbol_token_set"`
	SymbolTokenMask  string     `json:"symbol_token_masked"`
	SymbolToken      string     `json:"symbol_token,omitempty"`
	RetentionDays    int        `json:"retention_days"`
	MaxRetainedCount int        `json:"max_retained_events"`
	Stats            CrashStats `json:"stats"`
}
