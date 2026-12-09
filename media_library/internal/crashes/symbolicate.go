package crashes

import (
	"bytes"
	"debug/dwarf"
	"debug/elf"
	"debug/macho"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
)

const lcUUID uint32 = 0x1b

type ResolvedFrame struct {
	Function string
	Filename string
	LineNo   int
	ColNo    int
}

// InspectSymbolFile inspects an uploaded symbol file (ELF, Mach-O, obfuscation map, or raw)
// and extracts its kind, normalized debug_id, code_id, and target architecture.
func InspectSymbolFile(path, filename string) (kind, debugID, codeID, arch string, err error) {
	lowerName := strings.ToLower(strings.TrimSpace(filename))
	if strings.HasSuffix(lowerName, ".json") {
		raw, readErr := os.ReadFile(path)
		if readErr != nil {
			return "", "", "", "", readErr
		}
		var arr []string
		if jsonErr := json.Unmarshal(raw, &arr); jsonErr != nil {
			return "", "", "", "", fmt.Errorf("invalid obfuscation map JSON: %w", jsonErr)
		}
		if len(arr)%2 != 0 {
			return "", "", "", "", fmt.Errorf("obfuscation map JSON must contain an even number of strings")
		}
		return "obfuscation_map", "", "", "", nil
	}

	if ef, openErr := elf.Open(path); openErr == nil {
		defer ef.Close()
		codeID, debugID = extractELFBuildID(ef)
		arch = normalizeELFArch(ef.Machine)
		return "elf", debugID, codeID, arch, nil
	}

	if mf, openErr := macho.Open(path); openErr == nil {
		defer mf.Close()
		uuidHex := extractMachOUUID(mf)
		return "macho", uuidHex, uuidHex, normalizeMachOArch(mf.Cpu), nil
	}

	if fat, openErr := macho.OpenFat(path); openErr == nil {
		defer fat.Close()
		if len(fat.Arches) > 0 {
			uuidHex := extractMachOUUID(fat.Arches[0].File)
			archName := normalizeMachOArch(fat.Arches[0].File.Cpu)
			if len(fat.Arches) > 1 {
				archName = "universal"
			}
			return "macho", uuidHex, uuidHex, archName, nil
		}
		return "macho", "", "", "universal", nil
	}

	if strings.HasSuffix(lowerName, ".pdb") {
		return "pdb", "", "", "", nil
	}
	return "raw", "", "", "", nil
}

func extractELFBuildID(ef *elf.File) (codeID, debugID string) {
	for _, sec := range ef.Sections {
		if sec.Type != elf.SHT_NOTE {
			continue
		}
		data, err := sec.Data()
		if err != nil {
			continue
		}
		pos := 0
		for pos+12 <= len(data) {
			namesz := int(ef.ByteOrder.Uint32(data[pos : pos+4]))
			descsz := int(ef.ByteOrder.Uint32(data[pos+4 : pos+8]))
			noteType := ef.ByteOrder.Uint32(data[pos+8 : pos+12])
			pos += 12
			nameAligned := (namesz + 3) &^ 3
			descAligned := (descsz + 3) &^ 3
			if pos+nameAligned+descAligned > len(data) {
				break
			}
			name := string(bytes.TrimRight(data[pos:pos+namesz], "\x00"))
			desc := data[pos+nameAligned : pos+nameAligned+descsz]
			pos += nameAligned + descAligned
			if name == "GNU" && noteType == 3 && len(desc) > 0 {
				rawCodeID := strings.ToLower(hex.EncodeToString(desc))
				return rawCodeID, elfBuildIDToSentryDebugID(desc)
			}
		}
	}
	return "", ""
}

// elfBuildIDToSentryDebugID converts a GNU build-id byte slice to Sentry's UUID-ordered debug_id (32 lowercase hex chars).
func elfBuildIDToSentryDebugID(buildID []byte) string {
	var b [16]byte
	copy(b[:], buildID)
	swapped := [16]byte{
		b[3], b[2], b[1], b[0],
		b[5], b[4],
		b[7], b[6],
		b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15],
	}
	return strings.ToLower(hex.EncodeToString(swapped[:]))
}

func extractMachOUUID(mf *macho.File) string {
	for _, load := range mf.Loads {
		raw := load.Raw()
		if len(raw) >= 24 && mf.ByteOrder.Uint32(raw[0:4]) == lcUUID {
			return strings.ToLower(hex.EncodeToString(raw[8:24]))
		}
	}
	return ""
}

func normalizeELFArch(m elf.Machine) string {
	switch m {
	case elf.EM_AARCH64:
		return "arm64"
	case elf.EM_ARM:
		return "armeabi-v7a"
	case elf.EM_X86_64:
		return "x64"
	case elf.EM_386:
		return "x86"
	default:
		return ""
	}
}

func normalizeMachOArch(c macho.Cpu) string {
	switch c {
	case macho.CpuArm64:
		return "arm64"
	case macho.CpuAmd64:
		return "x64"
	default:
		return ""
	}
}

// ResolveSymbolAddresses resolves relative instruction offsets using DWARF/ELF tables in symbolPath.
func ResolveSymbolAddresses(symbolPath, kind string, relAddrs []uint64) (map[uint64]ResolvedFrame, error) {
	results := make(map[uint64]ResolvedFrame)
	if len(relAddrs) == 0 {
		return results, nil
	}

	switch kind {
	case "elf":
		ef, err := elf.Open(symbolPath)
		if err != nil {
			return results, err
		}
		defer ef.Close()

		var minExecVaddr uint64
		for _, p := range ef.Progs {
			if p.Type == elf.PT_LOAD && (p.Flags&elf.PF_X) != 0 {
				if minExecVaddr == 0 || p.Vaddr < minExecVaddr {
					minExecVaddr = p.Vaddr
				}
			}
		}

		dwarfData, dwErr := ef.DWARF()
		var resolver *dwarfResolver
		if dwErr == nil && dwarfData != nil {
			resolver = newDwarfResolver(dwarfData)
		}
		elfSyms, _ := ef.Symbols()
		dynSyms, _ := ef.DynamicSymbols()
		allSyms := append(elfSyms, dynSyms...)

		for _, addr := range relAddrs {
			if res, ok := resolveWithCandidates(resolver, allSyms, addr, minExecVaddr); ok {
				results[addr] = res
			}
		}
		return results, nil

	case "macho":
		resolveMachoFile := func(mf *macho.File) {
			var textBase uint64
			for _, seg := range mf.Loads {
				if s, ok := seg.(*macho.Segment); ok && s.Name == "__TEXT" {
					textBase = s.Addr
					break
				}
			}
			dwarfData, dwErr := mf.DWARF()
			if dwErr != nil || dwarfData == nil {
				return
			}
			resolver := newDwarfResolver(dwarfData)
			for _, addr := range relAddrs {
				if _, already := results[addr]; already {
					continue
				}
				if res, ok := resolveWithCandidates(resolver, nil, addr, textBase); ok {
					results[addr] = res
				}
			}
		}

		if mf, err := macho.Open(symbolPath); err == nil {
			defer mf.Close()
			resolveMachoFile(mf)
			return results, nil
		}
		if fat, err := macho.OpenFat(symbolPath); err == nil {
			defer fat.Close()
			for _, archSlice := range fat.Arches {
				resolveMachoFile(archSlice.File)
			}
			return results, nil
		}
		return results, fmt.Errorf("unable to open macho symbol file")
	default:
		return results, nil
	}
}

func resolveWithCandidates(resolver *dwarfResolver, syms []elf.Symbol, relAddr, baseVaddr uint64) (ResolvedFrame, bool) {
	candidates := make([]uint64, 0, 4)
	candidates = append(candidates, relAddr)
	if relAddr > 0 {
		candidates = append(candidates, relAddr-1)
	}
	if baseVaddr > 0 && relAddr < baseVaddr {
		candidates = append(candidates, baseVaddr+relAddr)
		if baseVaddr+relAddr > 0 {
			candidates = append(candidates, baseVaddr+relAddr-1)
		}
	}

	if resolver != nil {
		for _, pc := range candidates {
			if res, ok := resolver.lookup(pc); ok {
				return res, true
			}
		}
	}
	for _, pc := range candidates {
		for _, sym := range syms {
			if sym.Value == 0 || sym.Size == 0 {
				continue
			}
			if pc >= sym.Value && pc < sym.Value+sym.Size && sym.Name != "" {
				return ResolvedFrame{Function: sym.Name}, true
			}
		}
	}
	return ResolvedFrame{}, false
}

type cuIndex struct {
	entry  *dwarf.Entry
	ranges [][2]uint64
}

type dwarfResolver struct {
	data    *dwarf.Data
	cus     []cuIndex
	nameMap map[dwarf.Offset]string
}

func newDwarfResolver(data *dwarf.Data) *dwarfResolver {
	dr := &dwarfResolver{
		data:    data,
		nameMap: make(map[dwarf.Offset]string),
	}
	r := data.Reader()
	for {
		entry, err := r.Next()
		if err != nil || entry == nil {
			break
		}
		if entry.Tag == dwarf.TagCompileUnit {
			ranges, _ := data.Ranges(entry)
			dr.cus = append(dr.cus, cuIndex{entry: entry, ranges: ranges})
			r.SkipChildren()
			continue
		}
		if entry.Children {
			r.SkipChildren()
		}
	}
	return dr
}

func (d *dwarfResolver) lookup(pc uint64) (ResolvedFrame, bool) {
	var best ResolvedFrame
	var foundCU *dwarf.Entry

	// Prefer CU whose ranges explicitly include pc, otherwise scan CUs with LineReader.SeekPC
	for _, cu := range d.cus {
		if len(cu.ranges) == 0 || rangesContain(cu.ranges, pc) {
			lr, err := d.data.LineReader(cu.entry)
			if err != nil || lr == nil {
				continue
			}
			var le dwarf.LineEntry
			if err := lr.SeekPC(pc, &le); err == nil && le.File != nil {
				best.Filename = normalizeDwarfFilename(le.File.Name)
				best.LineNo = le.Line
				best.ColNo = le.Column
				foundCU = cu.entry
				break
			}
		}
	}

	if foundCU == nil {
		for _, cu := range d.cus {
			if rangesContain(cu.ranges, pc) {
				foundCU = cu.entry
				break
			}
		}
	}
	if foundCU == nil {
		return ResolvedFrame{}, false
	}

	if fn := d.findFunctionInCU(foundCU, pc); fn != "" {
		best.Function = fn
	}
	if best.Function == "" && best.Filename == "" {
		return ResolvedFrame{}, false
	}
	return best, true
}

func (d *dwarfResolver) findFunctionInCU(cu *dwarf.Entry, pc uint64) string {
	if !cu.Children {
		return ""
	}
	r := d.data.Reader()
	r.Seek(cu.Offset)
	if _, err := r.Next(); err != nil {
		return ""
	}
	depth := 1
	bestName := ""
	bestSpan := uint64(0)

	for depth > 0 {
		entry, err := r.Next()
		if err != nil || entry == nil {
			break
		}
		if entry.Tag == 0 {
			depth--
			continue
		}
		if entry.Children {
			depth++
		}

		// Record subprogram names for DW_AT_abstract_origin lookups from inlined subroutines
		if entry.Tag == dwarf.TagSubprogram {
			if name := extractEntryName(entry); name != "" {
				d.nameMap[entry.Offset] = name
			}
		}

		if entry.Tag == dwarf.TagSubprogram || entry.Tag == dwarf.TagInlinedSubroutine {
			rs, rErr := d.data.Ranges(entry)
			if rErr != nil || !rangesContain(rs, pc) {
				continue
			}
			name := extractEntryName(entry)
			if name == "" {
				if originOff, ok := entry.Val(dwarf.AttrAbstractOrigin).(dwarf.Offset); ok {
					name = d.lookupNameByOffset(originOff)
				}
			}
			if name == "" {
				continue
			}
			span := rangeSpanForPC(rs, pc)
			if bestName == "" || (span > 0 && (bestSpan == 0 || span <= bestSpan)) {
				bestName = name
				bestSpan = span
			}
		}
	}
	return bestName
}

func (d *dwarfResolver) lookupNameByOffset(off dwarf.Offset) string {
	if cached, ok := d.nameMap[off]; ok {
		return cached
	}
	r := d.data.Reader()
	r.Seek(off)
	entry, err := r.Next()
	if err != nil || entry == nil {
		return ""
	}
	name := extractEntryName(entry)
	if name != "" {
		d.nameMap[off] = name
	}
	return name
}

func extractEntryName(entry *dwarf.Entry) string {
	if s, ok := entry.Val(dwarf.AttrName).(string); ok && strings.TrimSpace(s) != "" {
		return strings.TrimSpace(s)
	}
	if s, ok := entry.Val(dwarf.AttrLinkageName).(string); ok && strings.TrimSpace(s) != "" {
		return strings.TrimSpace(s)
	}
	return ""
}

func rangesContain(rs [][2]uint64, pc uint64) bool {
	for _, r := range rs {
		if pc >= r[0] && pc < r[1] {
			return true
		}
	}
	return false
}

func rangeSpanForPC(rs [][2]uint64, pc uint64) uint64 {
	for _, r := range rs {
		if pc >= r[0] && pc < r[1] {
			return r[1] - r[0]
		}
	}
	return 0
}

func normalizeDwarfFilename(raw string) string {
	clean := filepath.ToSlash(strings.TrimSpace(raw))
	for _, marker := range []string{"package:", "/lib/", "/packages/"} {
		if idx := strings.Index(clean, marker); idx >= 0 {
			if marker == "package:" {
				return clean[idx:]
			}
			return strings.TrimPrefix(clean[idx:], "/")
		}
	}
	return clean
}

// SymbolicateEvent resolves unsymbolicated instruction addresses on frames against available symbol files
// and applies any matching Dart obfuscation map. Returns true if any symbolication occurred.
func SymbolicateEvent(ev *ParsedEvent, symbols []SymbolRecord) bool {
	if ev == nil || len(symbols) == 0 {
		return false
	}

	// 1. Apply Dart obfuscation maps matching release/dist first
	for _, sym := range symbols {
		if sym.Kind != "obfuscation_map" || sym.FilePath == "" {
			continue
		}
		if symbolMatchesEventMeta(sym, ev, "") {
			applyObfuscationMap(ev, sym.FilePath)
		}
	}

	// 2. Match DebugImages to SymbolRecords and collect addresses per symbol record
	type addrLookup struct {
		symbol  SymbolRecord
		addrSet map[uint64]struct{}
	}
	lookups := make(map[string]*addrLookup) // key: symbol.ID

	type frameRef struct {
		sliceKind string // "exc" | "thr"
		outerIdx  int
		frameIdx  int
		symID     string
		relAddr   uint64
	}
	var pending []frameRef

	collectFrame := func(sliceKind string, outerIdx, frameIdx int, f StackFrame) {
		if f.InstructionAddr == "" {
			return
		}
		// Skip frames that are already richly symbolicated
		if f.Symbolicated && f.Filename != "" && f.LineNo > 0 {
			return
		}
		absAddr, ok := parseHexUint64(f.InstructionAddr)
		if !ok {
			return
		}
		img, relAddr, ok := matchDebugImage(ev, f, absAddr)
		var sym *SymbolRecord
		if ok {
			sym = findBestSymbol(symbols, ev, &img, f)
		} else {
			sym = findBestSymbol(symbols, ev, nil, f)
			relAddr = absAddr
		}
		if sym == nil || sym.FilePath == "" || (sym.Kind != "elf" && sym.Kind != "macho") {
			return
		}
		entry, exists := lookups[sym.ID]
		if !exists {
			entry = &addrLookup{
				symbol:  *sym,
				addrSet: make(map[uint64]struct{}),
			}
			lookups[sym.ID] = entry
		}
		entry.addrSet[relAddr] = struct{}{}
		pending = append(pending, frameRef{
			sliceKind: sliceKind,
			outerIdx:  outerIdx,
			frameIdx:  frameIdx,
			symID:     sym.ID,
			relAddr:   relAddr,
		})
	}

	for ei, ex := range ev.Exceptions {
		for fi, f := range ex.Frames {
			collectFrame("exc", ei, fi, f)
		}
	}
	for ti, th := range ev.Threads {
		for fi, f := range th.Frames {
			collectFrame("thr", ti, fi, f)
		}
	}

	if len(pending) == 0 {
		return false
	}

	resolvedBySym := make(map[string]map[uint64]ResolvedFrame, len(lookups))
	usedDebugIDs := make(map[string]struct{})
	for symID, item := range lookups {
		addrs := make([]uint64, 0, len(item.addrSet))
		for a := range item.addrSet {
			addrs = append(addrs, a)
		}
		sort.Slice(addrs, func(i, j int) bool { return addrs[i] < addrs[j] })
		resMap, err := ResolveSymbolAddresses(item.symbol.FilePath, item.symbol.Kind, addrs)
		if err != nil || len(resMap) == 0 {
			continue
		}
		resolvedBySym[symID] = resMap
		idTag := firstNonEmpty(item.symbol.DebugID, item.symbol.CodeID, item.symbol.Filename)
		if idTag != "" {
			usedDebugIDs[idTag] = struct{}{}
		}
	}

	if len(resolvedBySym) == 0 {
		return false
	}

	applied := false
	applyToFrame := func(f *StackFrame, res ResolvedFrame) {
		if res.Function == "" && res.Filename == "" {
			return
		}
		if f.RawFunction == "" && f.Function != "" && f.Function != res.Function {
			f.RawFunction = f.Function
		}
		if res.Function != "" {
			f.Function = res.Function
		}
		if res.Filename != "" {
			f.Filename = res.Filename
		}
		if res.LineNo > 0 {
			f.LineNo = res.LineNo
		}
		if res.ColNo > 0 {
			f.ColNo = res.ColNo
		}
		f.Symbolicated = true
		if strings.Contains(f.Filename, "package:dsplay/") || strings.Contains(f.Filename, "package:plezy/") ||
			strings.HasPrefix(f.Filename, "lib/") {
			f.InApp = true
		}
		applied = true
	}

	for _, ref := range pending {
		symRes, ok := resolvedBySym[ref.symID]
		if !ok {
			continue
		}
		res, ok := symRes[ref.relAddr]
		if !ok {
			continue
		}
		if ref.sliceKind == "exc" {
			applyToFrame(&ev.Exceptions[ref.outerIdx].Frames[ref.frameIdx], res)
		} else {
			applyToFrame(&ev.Threads[ref.outerIdx].Frames[ref.frameIdx], res)
		}
	}

	if applied {
		ev.Symbolicated = true
		for id := range usedDebugIDs {
			ev.SymbolDebugIDs = append(ev.SymbolDebugIDs, id)
		}
		sort.Strings(ev.SymbolDebugIDs)
		if c := DeriveCulprit(ev); c != "" {
			ev.Culprit = c
		}
		ev.Fingerprint = ComputeFingerprint(ev, ev.ExplicitFingerprint)
	}
	return applied
}

func matchDebugImage(ev *ParsedEvent, f StackFrame, absAddr uint64) (DebugImage, uint64, bool) {
	if len(ev.DebugImages) == 0 {
		return DebugImage{}, absAddr, false
	}
	if strings.HasPrefix(f.AddrMode, "rel:") {
		if idx, err := strconv.Atoi(strings.TrimPrefix(f.AddrMode, "rel:")); err == nil && idx >= 0 && idx < len(ev.DebugImages) {
			return ev.DebugImages[idx], absAddr, true
		}
	}
	if imgBase, ok := parseHexUint64(f.ImageAddr); ok && imgBase > 0 && absAddr >= imgBase {
		rel := absAddr - imgBase
		for _, img := range ev.DebugImages {
			if base, ok2 := parseHexUint64(img.ImageAddr); ok2 && base == imgBase {
				return img, rel, true
			}
		}
	}
	for _, img := range ev.DebugImages {
		base, ok := parseHexUint64(img.ImageAddr)
		if !ok {
			continue
		}
		if img.ImageSize > 0 {
			if absAddr >= base && absAddr < base+img.ImageSize {
				return img, absAddr - base, true
			}
		} else if len(ev.DebugImages) == 1 && absAddr >= base {
			return img, absAddr - base, true
		}
	}
	return DebugImage{}, absAddr, false
}

func findBestSymbol(symbols []SymbolRecord, ev *ParsedEvent, img *DebugImage, f StackFrame) *SymbolRecord {
	if img != nil {
		// Pass 1: exact debug_id or code_id match
		for i := range symbols {
			s := &symbols[i]
			if s.Kind != "elf" && s.Kind != "macho" {
				continue
			}
			if img.DebugID != "" && s.DebugID != "" && NormalizeDebugID(s.DebugID) == NormalizeDebugID(img.DebugID) {
				return s
			}
			if img.CodeID != "" && s.CodeID != "" && strings.EqualFold(s.CodeID, img.CodeID) {
				return s
			}
			if img.DebugID != "" && s.CodeID != "" && len(s.CodeID) >= 32 && NormalizeDebugID(s.CodeID) == NormalizeDebugID(img.DebugID) {
				return s
			}
		}
		// Pass 2: release + dist + arch fallback
		for i := range symbols {
			s := &symbols[i]
			if s.Kind != "elf" && s.Kind != "macho" {
				continue
			}
			if symbolMatchesEventMeta(*s, ev, img.Arch) {
				return s
			}
		}
		return nil
	}

	// Without debug_meta image, match only if single candidate exists for (release, dist, package arch)
	var archHint string
	if strings.Contains(strings.ToLower(f.Package), "arm64") {
		archHint = "arm64"
	} else if strings.Contains(strings.ToLower(f.Package), "x64") || strings.Contains(strings.ToLower(f.Package), "x86_64") {
		archHint = "x64"
	}
	for i := range symbols {
		s := &symbols[i]
		if s.Kind != "elf" && s.Kind != "macho" {
			continue
		}
		if ev.Release != "" && symbolMatchesEventMeta(*s, ev, archHint) {
			return s
		}
	}
	return nil
}

func symbolMatchesEventMeta(sym SymbolRecord, ev *ParsedEvent, arch string) bool {
	if sym.Release != "" && ev.Release != "" && sym.Release != ev.Release {
		return false
	}
	if sym.Dist != "" && ev.Dist != "" && sym.Dist != ev.Dist {
		return false
	}
	if sym.Platform != "" && ev.Platform != "" && ev.Platform != "unknown" && sym.Platform != ev.Platform {
		return false
	}
	if arch != "" && sym.Arch != "" && sym.Arch != "universal" && !strings.EqualFold(sym.Arch, arch) {
		return false
	}
	// Require at least release match when matching heuristically
	return sym.Release != "" && ev.Release != ""
}

func applyObfuscationMap(ev *ParsedEvent, mapPath string) {
	raw, err := os.ReadFile(mapPath)
	if err != nil {
		return
	}
	var pairs []string
	if err := json.Unmarshal(raw, &pairs); err != nil || len(pairs) < 2 {
		return
	}
	deobf := make(map[string]string, len(pairs)/2)
	for i := 0; i+1 < len(pairs); i += 2 {
		orig := strings.TrimSpace(pairs[i])
		obf := strings.TrimSpace(pairs[i+1])
		if obf != "" && orig != "" && obf != orig {
			deobf[obf] = orig
		}
	}
	if len(deobf) == 0 {
		return
	}
	for i := range ev.Exceptions {
		if mapped, ok := deobf[ev.Exceptions[i].Type]; ok {
			ev.Exceptions[i].Type = mapped
		}
	}
	ev.Title, ev.Subtitle = deriveTitleAndSubtitle(ev, "")
}
