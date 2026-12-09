package crashes

import (
	"bytes"
	"debug/elf"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"io.github.fu5502/media_library/internal/db"
	"io.github.fu5502/media_library/internal/vault"
)

func openCrashTestStore(t *testing.T) *db.Store {
	t.Helper()
	dir := t.TempDir()
	v, err := vault.Open(dir, "")
	if err != nil {
		t.Fatalf("open vault: %v", err)
	}
	s, err := db.Open(dir, v)
	if err != nil {
		t.Fatalf("open store: %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })
	return s
}

func makeEnvelope(eventID string, eventJSON string, extraItems ...string) []byte {
	var b bytes.Buffer
	fmt.Fprintf(&b, `{"event_id":%q,"sent_at":"2026-12-05T10:00:00Z"}`+"\n", eventID)
	if eventJSON != "" {
		fmt.Fprintf(&b, `{"type":"event","length":%d}`+"\n", len(eventJSON))
		b.WriteString(eventJSON)
		b.WriteByte('\n')
	}
	for _, item := range extraItems {
		b.WriteString(item)
		if !strings.HasSuffix(item, "\n") {
			b.WriteByte('\n')
		}
	}
	return b.Bytes()
}

// buildSyntheticELFWithDWARF builds a minimal valid 64-bit little-endian ELF AArch64 binary
// containing .note.gnu.build-id and DWARF v4 debug sections mapping PC [0x1010, 0x1040)
// to "PlayerController.openStream" at "package:dsplay/screens/player_screen.dart:42".
func buildSyntheticELFWithDWARF(buildID [16]byte) []byte {
	var body bytes.Buffer

	// Reserve 64-byte ELF header + 56-byte PT_LOAD program header
	const ehdrSize = 64
	const phdrSize = 56
	const shdrSize = 64
	body.Write(make([]byte, ehdrSize+phdrSize))

	type secSpec struct {
		name      string
		shType    uint32
		shFlags   uint64
		align     uint64
		data      []byte
		nameOff   uint32
		fileOff   uint64
	}

	// 1. .note.gnu.build-id
	var note bytes.Buffer
	_ = binary.Write(&note, binary.LittleEndian, uint32(4)) // namesz
	_ = binary.Write(&note, binary.LittleEndian, uint32(len(buildID)))
	_ = binary.Write(&note, binary.LittleEndian, uint32(3)) // NT_GNU_BUILD_ID
	note.WriteString("GNU\x00")
	note.Write(buildID[:])

	// 2. .debug_abbrev
	debugAbbrev := []byte{
		// Abbrev 1: DW_TAG_compile_unit (0x11), DW_CHILDREN_yes (1)
		0x01, 0x11, 0x01,
		0x03, 0x08, // DW_AT_name, DW_FORM_string
		0x11, 0x01, // DW_AT_low_pc, DW_FORM_addr
		0x12, 0x06, // DW_AT_high_pc, DW_FORM_data4 (offset relative to low_pc)
		0x10, 0x17, // DW_AT_stmt_list, DW_FORM_sec_offset
		0x00, 0x00,
		// Abbrev 2: DW_TAG_subprogram (0x2e), DW_CHILDREN_no (0)
		0x02, 0x2e, 0x00,
		0x03, 0x08, // DW_AT_name, DW_FORM_string
		0x11, 0x01, // DW_AT_low_pc, DW_FORM_addr
		0x12, 0x06, // DW_AT_high_pc, DW_FORM_data4
		0x00, 0x00,
		0x00,
	}

	// 3. .debug_info (DWARF v4)
	var cuBody bytes.Buffer
	_ = binary.Write(&cuBody, binary.LittleEndian, uint16(4)) // version
	_ = binary.Write(&cuBody, binary.LittleEndian, uint32(0)) // debug_abbrev_offset
	cuBody.WriteByte(8)                                       // address_size
	cuBody.WriteByte(1)                                       // abbrev 1
	cuBody.WriteString("dart_aot\x00")
	_ = binary.Write(&cuBody, binary.LittleEndian, uint64(0x1000)) // low_pc
	_ = binary.Write(&cuBody, binary.LittleEndian, uint32(0x100))  // high_pc len
	_ = binary.Write(&cuBody, binary.LittleEndian, uint32(0))      // stmt_list
	cuBody.WriteByte(2)                                            // abbrev 2
	cuBody.WriteString("PlayerController.openStream\x00")
	_ = binary.Write(&cuBody, binary.LittleEndian, uint64(0x1000)) // low_pc
	_ = binary.Write(&cuBody, binary.LittleEndian, uint32(0x80))   // high_pc len
	cuBody.WriteByte(0)                                            // end children

	var debugInfo bytes.Buffer
	_ = binary.Write(&debugInfo, binary.LittleEndian, uint32(cuBody.Len()))
	debugInfo.Write(cuBody.Bytes())

	// 4. .debug_line (DWARF v4)
	var lineHdr bytes.Buffer
	lineHdr.WriteByte(1)                                  // min_inst_len
	lineHdr.WriteByte(1)                                  // max_ops_per_inst
	lineHdr.WriteByte(1)                                  // default_is_stmt
	lineHdr.WriteByte(0xfb)                               // line_base = -5
	lineHdr.WriteByte(14)                                 // line_range = 14
	lineHdr.WriteByte(13)                                 // opcode_base = 13
	lineHdr.Write([]byte{0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1})
	lineHdr.WriteByte(0) // include_directories empty
	lineHdr.WriteString("package:dsplay/screens/player_screen.dart\x00")
	lineHdr.Write([]byte{0, 0, 0}) // dir=0, mtime=0, size=0
	lineHdr.WriteByte(0)           // end file_names

	var lineProg bytes.Buffer
	// DW_LNE_set_address (ext op 2) -> 0x1000
	lineProg.Write([]byte{0x00, 0x09, 0x02})
	_ = binary.Write(&lineProg, binary.LittleEndian, uint64(0x1000))
	// DW_LNS_advance_line (+41 -> line 42)
	lineProg.Write([]byte{0x03, 41})
	// DW_LNS_advance_pc (+0x10 -> 0x1010)
	lineProg.Write([]byte{0x02, 0x10})
	// DW_LNS_copy
	lineProg.WriteByte(0x01)
	// DW_LNS_advance_pc (+0x30 -> 0x1040)
	lineProg.Write([]byte{0x02, 0x30})
	// DW_LNE_end_sequence
	lineProg.Write([]byte{0x00, 0x01, 0x01})

	var lineUnitBody bytes.Buffer
	_ = binary.Write(&lineUnitBody, binary.LittleEndian, uint16(4))
	_ = binary.Write(&lineUnitBody, binary.LittleEndian, uint32(lineHdr.Len()))
	lineUnitBody.Write(lineHdr.Bytes())
	lineUnitBody.Write(lineProg.Bytes())

	var debugLine bytes.Buffer
	_ = binary.Write(&debugLine, binary.LittleEndian, uint32(lineUnitBody.Len()))
	debugLine.Write(lineUnitBody.Bytes())

	sections := []secSpec{
		{name: "", shType: uint32(elf.SHT_NULL), align: 0},
		{name: ".note.gnu.build-id", shType: uint32(elf.SHT_NOTE), shFlags: uint64(elf.SHF_ALLOC), align: 4, data: note.Bytes()},
		{name: ".debug_abbrev", shType: uint32(elf.SHT_PROGBITS), align: 1, data: debugAbbrev},
		{name: ".debug_info", shType: uint32(elf.SHT_PROGBITS), align: 1, data: debugInfo.Bytes()},
		{name: ".debug_line", shType: uint32(elf.SHT_PROGBITS), align: 1, data: debugLine.Bytes()},
		{name: ".shstrtab", shType: uint32(elf.SHT_STRTAB), align: 1},
	}

	var shstr bytes.Buffer
	shstr.WriteByte(0)
	for i := 1; i < len(sections); i++ {
		sections[i].nameOff = uint32(shstr.Len())
		shstr.WriteString(sections[i].name)
		shstr.WriteByte(0)
	}
	sections[len(sections)-1].data = shstr.Bytes()

	for i := 1; i < len(sections); i++ {
		for body.Len()%8 != 0 {
			body.WriteByte(0)
		}
		sections[i].fileOff = uint64(body.Len())
		body.Write(sections[i].data)
	}

	for body.Len()%8 != 0 {
		body.WriteByte(0)
	}
	shoff := uint64(body.Len())
	for _, sec := range sections {
		var sh [shdrSize]byte
		binary.LittleEndian.PutUint32(sh[0:4], sec.nameOff)
		binary.LittleEndian.PutUint32(sh[4:8], sec.shType)
		binary.LittleEndian.PutUint64(sh[8:16], sec.shFlags)
		binary.LittleEndian.PutUint64(sh[24:32], sec.fileOff)
		binary.LittleEndian.PutUint64(sh[32:40], uint64(len(sec.data)))
		binary.LittleEndian.PutUint64(sh[48:56], sec.align)
		body.Write(sh[:])
	}

	out := body.Bytes()
	// Write ELF64 header
	copy(out[0:4], "\x7fELF")
	out[4] = byte(elf.ELFCLASS64)
	out[5] = byte(elf.ELFDATA2LSB)
	out[6] = 1
	binary.LittleEndian.PutUint16(out[16:18], uint16(elf.ET_DYN))
	binary.LittleEndian.PutUint16(out[18:20], uint16(elf.EM_AARCH64))
	binary.LittleEndian.PutUint32(out[20:24], 1)
	binary.LittleEndian.PutUint64(out[32:40], ehdrSize) // e_phoff
	binary.LittleEndian.PutUint64(out[40:48], shoff)    // e_shoff
	binary.LittleEndian.PutUint16(out[52:54], ehdrSize)
	binary.LittleEndian.PutUint16(out[54:56], phdrSize)
	binary.LittleEndian.PutUint16(out[56:58], 1)
	binary.LittleEndian.PutUint16(out[58:60], shdrSize)
	binary.LittleEndian.PutUint16(out[60:62], uint16(len(sections)))
	binary.LittleEndian.PutUint16(out[62:64], uint16(len(sections)-1))

	// Write PT_LOAD program header
	ph := out[ehdrSize : ehdrSize+phdrSize]
	binary.LittleEndian.PutUint32(ph[0:4], uint32(elf.PT_LOAD))
	binary.LittleEndian.PutUint32(ph[4:8], uint32(elf.PF_R|elf.PF_X))
	binary.LittleEndian.PutUint64(ph[8:16], 0)     // p_offset
	binary.LittleEndian.PutUint64(ph[16:24], 0)    // p_vaddr
	binary.LittleEndian.PutUint64(ph[24:32], 0)    // p_paddr
	binary.LittleEndian.PutUint64(ph[32:40], 0x2000)
	binary.LittleEndian.PutUint64(ph[40:48], 0x2000)
	binary.LittleEndian.PutUint64(ph[48:56], 0x1000)

	return out
}

func TestParseSentryAuthKey(t *testing.T) {
	req, _ := http.NewRequest(http.MethodPost, "/api/1/envelope/?sentry_key=qkey123", nil)
	if got := ParseSentryAuthKey(req); got != "qkey123" {
		t.Fatalf("query sentry_key = %q, want qkey123", got)
	}
	req.Header.Set("X-Sentry-Auth", "Sentry sentry_version=7, sentry_client=sentry.dart.flutter/9.30.0, sentry_key=hdrkey999")
	if got := ParseSentryAuthKey(req); got != "hdrkey999" {
		t.Fatalf("header sentry_key = %q, want hdrkey999", got)
	}
}

func TestEnvelopeParsingAndEventStorage(t *testing.T) {
	store := openCrashTestStore(t)
	svc := NewService(store)
	fixed := time.Date(2026, 12, 5, 14, 0, 0, 0, time.UTC)
	svc.SetClock(func() time.Time { return fixed })

	eventJSON := `{
		"event_id":"11112222333344445555666677778888",
		"timestamp":1796479200.5,
		"level":"fatal",
		"platform":"native",
		"release":"dsplay@2.26.45+abcdef1",
		"dist":"github-windows-x64",
		"environment":"production",
		"tags":[["is_tv","true"],["android_exit.reason","native_crash"]],
		"contexts":{
			"os":{"name":"Windows","version":"10.0.22631"},
			"device":{"model":"Desktop PC"},
			"app":{"app_version":"2.26.45","app_build":"205"}
		},
		"exception":{"values":[{
			"type":"EXCEPTION_ACCESS_VIOLATION",
			"value":"Fatal native crash in libmpv-2.dll",
			"mechanism":{"type":"minidump","handled":false},
			"stacktrace":{"frames":[{"function":"mpv_render_context_render","filename":"libmpv-2.dll","lineno":0,"platform":"native","in_app":false}]}
		}]},
		"breadcrumbs":{"values":[{"timestamp":"2026-12-05T13:59:58Z","category":"app.log","level":"info","message":"Opening stream"}]}
	}`
	attachHdr := `{"type":"attachment","filename":"startup.log","content_type":"text/plain","length":5}`
	envBytes := makeEnvelope("11112222333344445555666677778888", eventJSON, attachHdr+"\nhello", `{"type":"client_report","length":2}`+"\n{}")

	evID, stored, err := svc.IngestEnvelope("1", envBytes, "203.0.113.5")
	if err != nil || !stored || evID != "11112222333344445555666677778888" {
		t.Fatalf("ingest failed: id=%q stored=%v err=%v", evID, stored, err)
	}

	// Idempotent duplicate delivery
	_, stored2, err := svc.IngestEnvelope("1", envBytes, "203.0.113.5")
	if err != nil || stored2 {
		t.Fatalf("expected duplicate event_id to be ignored idempotently: stored=%v err=%v", stored2, err)
	}

	detail, err := svc.GetEvent(evID)
	if err != nil {
		t.Fatalf("get event: %v", err)
	}
	if !detail.IsNative || !detail.IsTV || detail.Platform != "windows" {
		t.Fatalf("unexpected classification: native=%v tv=%v platform=%q", detail.IsNative, detail.IsTV, detail.Platform)
	}
	if detail.Title != "EXCEPTION_ACCESS_VIOLATION" || len(detail.Parsed.Attachments) != 1 || detail.Parsed.Attachments[0].Filename != "startup.log" {
		t.Fatalf("unexpected parsed detail: %+v", detail)
	}
}

func TestELFDWARFSymbolicationAndLateResymbolication(t *testing.T) {
	store := openCrashTestStore(t)
	svc := NewService(store)

	buildID := [16]byte{0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08}
	elfBytes := buildSyntheticELFWithDWARF(buildID)
	codeIDHex := strings.ToLower(hex.EncodeToString(buildID[:]))
	debugIDHex := elfBuildIDToSentryDebugID(buildID[:])

	// 1. Ingest unsymbolicated Dart/native event BEFORE symbols exist
	eventJSON := fmt.Sprintf(`{
		"event_id":"aaaabbbbccccddddeeeeffff00001111",
		"timestamp":"2026-12-05T14:10:00Z",
		"level":"error",
		"platform":"dart",
		"release":"dsplay@2.26.45+92b2f6a",
		"dist":"github-android-apk",
		"contexts":{"os":{"name":"Android","version":"14"},"device":{"brand":"Xiaomi","model":"MiTV"}},
		"debug_meta":{"images":[{"type":"elf","debug_id":%q,"code_id":%q,"image_addr":"0x7000000000","image_size":16384,"arch":"arm64"}]},
		"exception":{"values":[{
			"type":"ObfuscatedClass",
			"value":"Null check operator used on a null value",
			"mechanism":{"type":"FlutterError","handled":false},
			"stacktrace":{"frames":[{"function":"_k","instruction_addr":"0x7000001020","addr_mode":"abs","in_app":false}]}
		}]}
	}`, debugIDHex, codeIDHex)

	evID, stored, err := svc.IngestEnvelope("1", makeEnvelope("aaaabbbbccccddddeeeeffff00001111", eventJSON), "198.51.100.2")
	if err != nil || !stored {
		t.Fatalf("ingest failed: %v", err)
	}
	before, err := svc.GetEvent(evID)
	if err != nil || before.Symbolicated {
		t.Fatalf("expected unsymbolicated event initially, got sym=%v err=%v", before.Symbolicated, err)
	}

	// 2. Upload ELF symbol file + Dart obfuscation map -> triggers automatic re-symbolication!
	symRec, resymCount, err := svc.UploadSymbol(SymbolUploadInput{
		Release:  "dsplay@2.26.45+92b2f6a",
		Dist:     "github-android-apk",
		Platform: "android",
		Filename: "app.android-arm64.symbols",
		Data:     elfBytes,
	})
	if err != nil {
		t.Fatalf("upload elf symbol: %v", err)
	}
	if symRec.Kind != "elf" || symRec.Arch != "arm64" || symRec.DebugID != debugIDHex || symRec.CodeID != codeIDHex {
		t.Fatalf("unexpected inspected symbol metadata: %+v (want debug_id=%s code_id=%s)", symRec, debugIDHex, codeIDHex)
	}
	if resymCount != 1 {
		t.Fatalf("expected 1 auto-resymbolicated event, got %d", resymCount)
	}

	_, _, err = svc.UploadSymbol(SymbolUploadInput{
		Release:  "dsplay@2.26.45+92b2f6a",
		Dist:     "github-android-apk",
		Platform: "android",
		Filename: "obfuscation.map.json",
		Data:     []byte(`["PlayerStateException","ObfuscatedClass"]`),
	})
	if err != nil {
		t.Fatalf("upload obfuscation map: %v", err)
	}

	after, err := svc.ResymbolicateEvent(evID)
	if err != nil {
		t.Fatalf("resymbolicate event: %v", err)
	}
	if !after.Symbolicated {
		t.Fatalf("expected event to be marked symbolicated")
	}
	f := after.Parsed.Exceptions[0].Frames[0]
	if f.Function != "PlayerController.openStream" || f.Filename != "package:dsplay/screens/player_screen.dart" || f.LineNo != 42 || !f.InApp {
		t.Fatalf("unexpected symbolized frame: %+v", f)
	}
	if after.Title != "PlayerStateException" {
		t.Fatalf("expected deobfuscated exception title PlayerStateException, got %q", after.Title)
	}
}
