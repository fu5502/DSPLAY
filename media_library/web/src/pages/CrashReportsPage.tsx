import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Bug,
  Calendar,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Copy,
  Cpu,
  Download,
  Eye,
  EyeOff,
  FileCode2,
  KeyRound,
  Laptop,
  Layers,
  Loader2,
  MonitorSmartphone,
  RefreshCw,
  RotateCcw,
  Search,
  ShieldAlert,
  Smartphone,
  Sparkles,
  Trash2,
  Tv,
  Upload,
  X,
} from 'lucide-react';
import { api, formatBytes, formatDateTime, formatRelativeTime } from '../api/client';
import { CustomSelect, type SelectOption } from '../components/CustomSelect';
import { ModalBackdrop } from '../components/ModalBackdrop';
import { TableSkeleton } from '../components/Skeletons';
import { useApp } from '../contexts/AppContext';
import type {
  CrashConfig,
  CrashEventDetail,
  CrashEventSummary,
  CrashIssueGroup,
  CrashStackFrame,
  CrashSymbolRecord,
} from '../types';

const PAGE_SIZE = 25;

type ViewTab = 'issues' | 'events' | 'symbols';
type PlatformChipId = 'all' | 'android' | 'tv' | 'windows' | 'macos' | 'ios' | 'linux';
type KindChipId = 'all' | 'native' | 'dart';
type DatePresetId = 'all' | 'today' | '3d' | '7d' | '30d' | 'custom';
type DetailTab = 'stack' | 'breadcrumbs' | 'context' | 'raw';

const PLATFORM_CHIPS: Array<{ id: PlatformChipId; label: string }> = [
  { id: 'all', label: '全部端' },
  { id: 'android', label: 'Android' },
  { id: 'tv', label: '仅 TV' },
  { id: 'windows', label: 'Windows' },
  { id: 'macos', label: 'macOS' },
  { id: 'ios', label: 'iOS' },
  { id: 'linux', label: 'Linux' },
];

const KIND_CHIPS: Array<{ id: KindChipId; label: string }> = [
  { id: 'all', label: '全部类型' },
  { id: 'native', label: '仅原生崩溃' },
  { id: 'dart', label: '仅 Dart 异常' },
];

const PLATFORM_LABELS: Record<string, string> = {
  android: 'Android',
  windows: 'Windows',
  macos: 'macOS',
  ios: 'iOS',
  linux: 'Linux',
  unknown: '未知',
};

function toLocalDateStr(d: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function getDateRangeForPreset(preset: Exclude<DatePresetId, 'custom'>): { from: string; to: string } {
  if (preset === 'all') return { from: '', to: '' };
  const now = new Date();
  const to = toLocalDateStr(now);
  const offsetDays = preset === 'today' ? 0 : preset === '3d' ? 2 : preset === '7d' ? 6 : 29;
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate() - offsetDays);
  return { from: toLocalDateStr(start), to };
}

function PlatformIcon({ platform, isTv }: { platform: string; isTv?: boolean }) {
  if (isTv) return <Tv size={14} style={{ color: 'var(--accent)' }} />;
  switch (platform) {
    case 'android':
    case 'ios':
      return <Smartphone size={14} />;
    case 'windows':
    case 'macos':
    case 'linux':
      return <Laptop size={14} />;
    default:
      return <MonitorSmartphone size={14} />;
  }
}

function levelTagClass(level: string): string {
  switch (level) {
    case 'fatal':
    case 'error':
      return 'tag danger';
    case 'warning':
    case 'warn':
      return 'tag warning';
    default:
      return 'tag';
  }
}

function formatStackText(detail: CrashEventDetail): string {
  const lines: string[] = [];
  lines.push(`${detail.title}${detail.subtitle ? `: ${detail.subtitle}` : ''}`);
  lines.push(`Event: ${detail.event_id} | Platform: ${detail.platform} | Release: ${detail.release || '-'}`);
  lines.push('');
  for (const ex of detail.parsed.exceptions || []) {
    lines.push(`Exception: ${ex.type}${ex.value ? `: ${ex.value}` : ''} [${ex.mechanism_type || 'generic'}]`);
    const frames = [...(ex.frames || [])].reverse();
    for (const f of frames) {
      const fn = f.function || f.raw_function || '<unknown>';
      const loc = f.filename ? `${f.filename}${f.lineno ? `:${f.lineno}` : ''}` : f.instruction_addr || '-';
      lines.push(`  at ${fn} (${loc})${f.symbolicated ? ' [symbolicated]' : ''}`);
    }
    lines.push('');
  }
  for (const th of detail.parsed.threads || []) {
    if (!th.crashed && !(th.frames || []).length) continue;
    lines.push(`Thread ${th.id || '-'} (${th.name || 'unnamed'})${th.crashed ? ' [CRASHED]' : ''}`);
    const frames = [...(th.frames || [])].reverse();
    for (const f of frames) {
      const fn = f.function || f.raw_function || '<unknown>';
      const loc = f.filename ? `${f.filename}${f.lineno ? `:${f.lineno}` : ''}` : f.instruction_addr || '-';
      lines.push(`  at ${fn} (${loc})`);
    }
    lines.push('');
  }
  return lines.join('\n');
}

export const CrashReportsPage: React.FC = () => {
  const { toast } = useApp();

  const [tab, setTab] = useState<ViewTab>('issues');
  const [config, setConfig] = useState<CrashConfig | null>(null);
  const [setupOpen, setSetupOpen] = useState(false);
  const [setupAutoChecked, setSetupAutoChecked] = useState(false);
  const [revealToken, setRevealToken] = useState(false);
  const [rotating, setRotating] = useState<string | null>(null);

  const [issues, setIssues] = useState<CrashIssueGroup[]>([]);
  const [events, setEvents] = useState<CrashEventSummary[]>([]);
  const [symbols, setSymbols] = useState<CrashSymbolRecord[]>([]);
  const [total, setTotal] = useState(0);
  const [releases, setReleases] = useState<string[]>([]);
  const [loading, setLoading] = useState(true);

  const [platformChip, setPlatformChip] = useState<PlatformChipId>('all');
  const [kindChip, setKindChip] = useState<KindChipId>('all');
  const [selectedRelease, setSelectedRelease] = useState('');
  const [fingerprintFilter, setFingerprintFilter] = useState('');
  const [datePreset, setDatePreset] = useState<DatePresetId>('all');
  const [dateFrom, setDateFrom] = useState('');
  const [dateTo, setDateTo] = useState('');
  const [keywordInput, setKeywordInput] = useState('');
  const [activeKeyword, setActiveKeyword] = useState('');
  const [page, setPage] = useState(0);

  const [detailLoadingId, setDetailLoadingId] = useState<string | null>(null);
  const [detailModal, setDetailModal] = useState<CrashEventDetail | null>(null);
  const [detailTab, setDetailTab] = useState<DetailTab>('stack');
  const [showRawFrames, setShowRawFrames] = useState(false);
  const [resymbolicating, setResymbolicating] = useState(false);

  const [pruneModalOpen, setPruneModalOpen] = useState(false);
  const [pruning, setPruning] = useState(false);

  // Manual symbol upload form
  const [uploadModalOpen, setUploadModalOpen] = useState(false);
  const [uploadingSymbol, setUploadingSymbol] = useState(false);
  const [symFile, setSymFile] = useState<File | null>(null);
  const [symRelease, setSymRelease] = useState('');
  const [symDist, setSymDist] = useState('');
  const [symPlatform, setSymPlatform] = useState('');
  const [symArch, setSymArch] = useState('');

  useEffect(() => {
    const timer = window.setTimeout(() => {
      const next = keywordInput.trim();
      setActiveKeyword((prev) => {
        if (prev !== next) setPage(0);
        return next;
      });
    }, 250);
    return () => window.clearTimeout(timer);
  }, [keywordInput]);

  const loadConfig = useCallback(
    async (reveal = revealToken) => {
      try {
        const res = await api.getCrashConfig(reveal);
        setConfig(res.config);
        if (!setupAutoChecked) {
          setSetupAutoChecked(true);
          if ((res.config.stats?.total_events || 0) === 0) {
            setSetupOpen(true);
          }
        }
      } catch (err) {
        toast((err as Error).message, 'error');
      }
    },
    [revealToken, setupAutoChecked, toast]
  );

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const common = {
        platform: platformChip === 'all' || platformChip === 'tv' ? undefined : platformChip,
        is_tv: platformChip === 'tv' ? true : undefined,
        is_native: kindChip === 'all' ? undefined : kindChip === 'native',
        release: selectedRelease || undefined,
        date_from: dateFrom || undefined,
        date_to: dateTo || undefined,
        tz_offset: new Date().getTimezoneOffset(),
        q: activeKeyword || undefined,
        limit: PAGE_SIZE,
        offset: page * PAGE_SIZE,
      };
      if (tab === 'issues') {
        const res = await api.listCrashIssues(common);
        setIssues(res.items || []);
        setTotal(res.total || 0);
        setReleases(res.releases || []);
      } else if (tab === 'events') {
        const res = await api.listCrashEvents({
          ...common,
          fingerprint: fingerprintFilter || undefined,
        });
        setEvents(res.items || []);
        setTotal(res.total || 0);
        setReleases(res.releases || []);
      } else {
        const res = await api.listCrashSymbols(selectedRelease || undefined);
        setSymbols(res.items || []);
        setTotal((res.items || []).length);
      }
      await loadConfig(revealToken);
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setLoading(false);
    }
  }, [activeKeyword, dateFrom, dateTo, fingerprintFilter, kindChip, loadConfig, page, platformChip, revealToken, selectedRelease, tab, toast]);

  useEffect(() => {
    void load();
  }, [load]);

  const releaseOptions = useMemo<Array<SelectOption<string>>>(() => {
    const list: Array<SelectOption<string>> = [{ value: '', label: '全部版本' }];
    const seen = new Set<string>();
    for (const rel of releases) {
      if (!rel || seen.has(rel)) continue;
      seen.add(rel);
      list.push({ value: rel, label: rel });
    }
    if (selectedRelease && !seen.has(selectedRelease)) {
      list.push({ value: selectedRelease, label: selectedRelease });
    }
    return list;
  }, [releases, selectedRelease]);

  const applyDatePreset = (preset: Exclude<DatePresetId, 'custom'>) => {
    const { from, to } = getDateRangeForPreset(preset);
    setDatePreset(preset);
    setDateFrom(from);
    setDateTo(to);
    setPage(0);
  };

  const resetFilters = () => {
    setPlatformChip('all');
    setKindChip('all');
    setSelectedRelease('');
    setFingerprintFilter('');
    setDatePreset('all');
    setDateFrom('');
    setDateTo('');
    setKeywordInput('');
    setActiveKeyword('');
    setPage(0);
  };

  const handleCopy = async (text: string, label: string) => {
    try {
      await navigator.clipboard.writeText(text);
      toast(`已复制${label}`, 'success');
    } catch {
      toast('复制失败，请检查浏览器剪贴板权限', 'error');
    }
  };

  const handleToggleReveal = async () => {
    const next = !revealToken;
    setRevealToken(next);
    await loadConfig(next);
  };

  const handleRotateKeys = async (target: 'ingest' | 'symbol') => {
    const label = target === 'ingest' ? 'Sentry DSN 公钥' : '符号表上传 Token';
    if (!window.confirm(`确定重置${label}吗？重置后需要同步更新 GitHub Secrets 并重新构建客户端才能生效。`)) {
      return;
    }
    setRotating(target);
    try {
      const res = await api.rotateCrashKeys(target);
      setConfig(res.config);
      setRevealToken(true);
      toast(`已重置${label}`, 'success');
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setRotating(null);
    }
  };

  const handleOpenDetail = async (id: string) => {
    setDetailLoadingId(id);
    try {
      const res = await api.getCrashEvent(id);
      setDetailTab('stack');
      setShowRawFrames(false);
      setDetailModal(res.event);
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setDetailLoadingId(null);
    }
  };

  const handleResymbolicate = async () => {
    if (!detailModal || resymbolicating) return;
    setResymbolicating(true);
    try {
      const res = await api.resymbolicateCrashEvent(detailModal.id);
      setDetailModal(res.event);
      toast(res.event.symbolicated ? '已重新完成符号解析' : '未找到匹配的符号表或无需更新', 'success');
      await load();
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setResymbolicating(false);
    }
  };

  const handleDeleteEvent = async (id: string) => {
    if (!window.confirm(`确定删除崩溃事件 ${id} 吗？`)) return;
    try {
      await api.deleteCrashEvent(id);
      toast(`已删除崩溃事件 ${id}`, 'success');
      if (detailModal?.id === id) setDetailModal(null);
      await load();
    } catch (err) {
      toast((err as Error).message, 'error');
    }
  };

  const handleDeleteIssue = async (fp: string) => {
    if (!window.confirm(`确定删除问题分组 ${fp} 下的全部崩溃事件吗？`)) return;
    try {
      const res = await api.deleteCrashIssue(fp);
      toast(`已删除该分组下 ${res.deleted} 条事件`, 'success');
      await load();
    } catch (err) {
      toast((err as Error).message, 'error');
    }
  };

  const handlePrune = async (
    payload: { older_than_days?: number; release?: string; fingerprint?: string; all?: boolean },
    confirmText: string
  ) => {
    if (pruning) return;
    if (!window.confirm(confirmText)) return;
    setPruning(true);
    try {
      const res = await api.pruneCrashes(payload);
      toast(`已清理 ${res.deleted} 条崩溃记录`, 'success');
      setPruneModalOpen(false);
      setPage(0);
      await load();
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setPruning(false);
    }
  };

  const handleUploadSymbolSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!symFile || uploadingSymbol) return;
    setUploadingSymbol(true);
    try {
      const fd = new FormData();
      fd.append('file', symFile);
      if (symRelease.trim()) fd.append('release', symRelease.trim());
      if (symDist.trim()) fd.append('dist', symDist.trim());
      if (symPlatform.trim()) fd.append('platform', symPlatform.trim());
      if (symArch.trim()) fd.append('arch', symArch.trim());
      const res = await api.uploadCrashSymbol(fd);
      toast(
        `已上传符号表 ${res.symbol.filename}${res.resymbolicated > 0 ? `，并自动还原 ${res.resymbolicated} 条崩溃堆栈` : ''}`,
        'success'
      );
      setUploadModalOpen(false);
      setSymFile(null);
      await load();
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setUploadingSymbol(false);
    }
  };

  const handleDeleteSymbol = async (sym: CrashSymbolRecord) => {
    if (!window.confirm(`确定删除符号表 ${sym.filename} (${sym.release || '未绑定版本'}) 吗？`)) return;
    try {
      await api.deleteCrashSymbol(sym.id);
      toast(`已删除符号表 ${sym.filename}`, 'success');
      await load();
    } catch (err) {
      toast((err as Error).message, 'error');
    }
  };

  const handleDownloadRaw = (detail: CrashEventDetail) => {
    const blob = new Blob([detail.raw_event], { type: 'application/json;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `dsplay-crash-${detail.id}-${detail.event_id.slice(0, 8)}.json`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const sentryDsn = useMemo(() => {
    if (!config?.ingest_key) return '';
    return `${window.location.protocol}//${config.ingest_key}@${window.location.host}/${config.project_id}`;
  }, [config]);

  const symbolUploadUrl = useMemo(() => `${window.location.origin}/api/v1/crash-symbols/upload`, []);

  const totalPages = Math.max(1, Math.ceil(total / PAGE_SIZE));
  const hasFilters = Boolean(
    platformChip !== 'all' || kindChip !== 'all' || selectedRelease || fingerprintFilter || dateFrom || dateTo || activeKeyword
  );

  const prettyRawJSON = useMemo(() => {
    if (!detailModal?.raw_event) return '';
    try {
      return JSON.stringify(JSON.parse(detailModal.raw_event), null, 2);
    } catch {
      return detailModal.raw_event;
    }
  }, [detailModal]);

  const renderFrameList = (frames: CrashStackFrame[] | undefined, emptyText: string) => {
    if (!frames || frames.length === 0) {
      return <div className="muted-sm" style={{ padding: '10px 12px' }}>{emptyText}</div>;
    }
    const ordered = [...frames].reverse();
    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
        {ordered.map((f, idx) => {
          const fn = f.function || f.raw_function || '<unknown>';
          const loc = f.filename
            ? `${f.filename}${f.lineno ? `:${f.lineno}` : ''}${f.colno ? `:${f.colno}` : ''}`
            : f.package || f.module || '-';
          return (
            <div
              key={`${idx}-${f.instruction_addr || fn}`}
              style={{
                padding: '7px 10px',
                borderRadius: 8,
                background: f.in_app ? 'rgba(56, 189, 248, 0.08)' : 'rgba(255, 255, 255, 0.025)',
                border: f.in_app ? '1px solid rgba(56, 189, 248, 0.25)' : '1px solid var(--border-subtle)',
                fontFamily: 'var(--font-mono)',
                fontSize: 12,
              }}
            >
              <div className="flex-row" style={{ justifyContent: 'space-between', gap: 8, flexWrap: 'wrap' }}>
                <div style={{ fontWeight: f.in_app ? 700 : 500, color: f.in_app ? 'var(--text-primary)' : 'var(--text-secondary)' }}>
                  #{idx} {fn}
                </div>
                <div className="flex-row" style={{ gap: 6 }}>
                  {f.in_app && <span className="tag accent">应用代码</span>}
                  {f.symbolicated && <span className="tag">已还原</span>}
                  {f.platform && <span className="tag">{f.platform}</span>}
                </div>
              </div>
              <div className="muted-sm" style={{ marginTop: 2, wordBreak: 'break-all' }}>
                {loc}
                {(showRawFrames || !f.filename) && f.instruction_addr ? ` · pc=${f.instruction_addr}` : ''}
                {showRawFrames && f.raw_function && f.raw_function !== fn ? ` · raw=${f.raw_function}` : ''}
              </div>
            </div>
          );
        })}
      </div>
    );
  };

  return (
    <div className="page-stack">
      <div className="page-header">
        <div>
          <h1 className="page-title">客户端崩溃监控</h1>
          <p className="page-subtitle">
            自托管 Sentry Envelope 接收与 DWARF 符号表还原中心，支持 Dart 异常与 Windows / Android / macOS 原生崩溃自动聚合。
          </p>
        </div>
        <div className="flex-row" style={{ gap: 8 }}>
          <button type="button" className="btn btn-sm" onClick={() => setSetupOpen((v) => !v)}>
            <KeyRound size={13} /> 接入与密钥配置
          </button>
          <button type="button" className="btn btn-sm" onClick={() => void load()} disabled={loading}>
            <RefreshCw size={13} className={loading ? 'spin' : ''} /> 刷新
          </button>
          <button type="button" className="btn btn-danger btn-sm" onClick={() => setPruneModalOpen(true)}>
            <Trash2 size={13} /> 批量清理
          </button>
        </div>
      </div>

      {/* Summary Cards */}
      <div
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fit, minmax(150px, 1fr))',
          gap: 12,
        }}
      >
        <div className="card-box" style={{ padding: '14px 16px' }}>
          <div className="muted-sm">总崩溃事件</div>
          <div style={{ fontSize: 22, fontWeight: 700, marginTop: 4 }}>{config?.stats.total_events ?? 0}</div>
        </div>
        <div className="card-box" style={{ padding: '14px 16px' }}>
          <div className="muted-sm">近 24 小时</div>
          <div style={{ fontSize: 22, fontWeight: 700, marginTop: 4, color: (config?.stats.events_24h || 0) > 0 ? 'var(--warning)' : undefined }}>
            {config?.stats.events_24h ?? 0}
          </div>
        </div>
        <div className="card-box" style={{ padding: '14px 16px' }}>
          <div className="muted-sm">问题分组</div>
          <div style={{ fontSize: 22, fontWeight: 700, marginTop: 4 }}>{config?.stats.total_issues ?? 0}</div>
        </div>
        <div className="card-box" style={{ padding: '14px 16px' }}>
          <div className="muted-sm">原生崩溃</div>
          <div style={{ fontSize: 22, fontWeight: 700, marginTop: 4, color: (config?.stats.native_events || 0) > 0 ? 'var(--danger)' : undefined }}>
            {config?.stats.native_events ?? 0}
          </div>
        </div>
        <div className="card-box" style={{ padding: '14px 16px' }}>
          <div className="muted-sm">已符号化事件</div>
          <div style={{ fontSize: 22, fontWeight: 700, marginTop: 4 }}>{config?.stats.symbolicated_events ?? 0}</div>
        </div>
        <div className="card-box" style={{ padding: '14px 16px' }}>
          <div className="muted-sm">已上传符号表</div>
          <div style={{ fontSize: 22, fontWeight: 700, marginTop: 4 }}>{config?.stats.total_symbols ?? 0}</div>
        </div>
      </div>

      {/* Collapsible Setup / DSN Panel */}
      <div className="card-box" style={{ padding: 14 }}>
        <button
          type="button"
          className="flex-row"
          style={{ width: '100%', justifyContent: 'space-between', background: 'none', border: 'none', color: 'inherit', cursor: 'pointer', padding: 0 }}
          onClick={() => setSetupOpen((v) => !v)}
        >
          <div className="flex-row" style={{ gap: 8 }}>
            <KeyRound size={15} style={{ color: 'var(--accent)' }} />
            <span style={{ fontWeight: 600, fontSize: 13.5 }}>Sentry DSN 与 GitHub Actions Secrets 接入参数</span>
            <span className="muted-sm">（将以下 Secrets 写入 GitHub 仓库即可在下次构建自动开启崩溃上报与符号表上传）</span>
          </div>
          {setupOpen ? <ChevronUp size={16} /> : <ChevronDown size={16} />}
        </button>

        {setupOpen && config && (
          <div style={{ marginTop: 14, display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ display: 'grid', gridTemplateColumns: '190px 1fr auto', gap: 8, alignItems: 'center' }}>
              <span className="muted-sm" style={{ fontWeight: 600 }}>SENTRY_DSN</span>
              <code className="input" style={{ fontFamily: 'var(--font-mono)', fontSize: 12, padding: '6px 10px', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {sentryDsn}
              </code>
              <div className="flex-row" style={{ gap: 6 }}>
                <button type="button" className="btn btn-sm" onClick={() => void handleCopy(sentryDsn, 'SENTRY_DSN')}>
                  <Copy size={12} /> 复制
                </button>
                <button
                  type="button"
                  className="btn btn-sm"
                  disabled={rotating === 'ingest'}
                  onClick={() => void handleRotateKeys('ingest')}
                >
                  {rotating === 'ingest' ? <Loader2 size={12} className="spin" /> : <RotateCcw size={12} />} 重置
                </button>
              </div>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '190px 1fr auto', gap: 8, alignItems: 'center' }}>
              <span className="muted-sm" style={{ fontWeight: 600 }}>CRASH_SYMBOL_UPLOAD_URL</span>
              <code className="input" style={{ fontFamily: 'var(--font-mono)', fontSize: 12, padding: '6px 10px', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {symbolUploadUrl}
              </code>
              <button type="button" className="btn btn-sm" onClick={() => void handleCopy(symbolUploadUrl, 'CRASH_SYMBOL_UPLOAD_URL')}>
                <Copy size={12} /> 复制
              </button>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '190px 1fr auto', gap: 8, alignItems: 'center' }}>
              <span className="muted-sm" style={{ fontWeight: 600 }}>CRASH_SYMBOL_UPLOAD_TOKEN</span>
              <code className="input" style={{ fontFamily: 'var(--font-mono)', fontSize: 12, padding: '6px 10px', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {revealToken && config.symbol_token ? config.symbol_token : config.symbol_token_masked || '未设置'}
              </code>
              <div className="flex-row" style={{ gap: 6 }}>
                <button type="button" className="btn btn-sm" onClick={() => void handleToggleReveal()}>
                  {revealToken ? <EyeOff size={12} /> : <Eye size={12} />} {revealToken ? '隐藏' : '显示'}
                </button>
                {revealToken && config.symbol_token && (
                  <button
                    type="button"
                    className="btn btn-sm"
                    onClick={() => void handleCopy(config.symbol_token!, 'CRASH_SYMBOL_UPLOAD_TOKEN')}
                  >
                    <Copy size={12} /> 复制
                  </button>
                )}
                <button
                  type="button"
                  className="btn btn-sm"
                  disabled={rotating === 'symbol'}
                  onClick={() => void handleRotateKeys('symbol')}
                >
                  {rotating === 'symbol' ? <Loader2 size={12} className="spin" /> : <RotateCcw size={12} />} 重置
                </button>
              </div>
            </div>
          </div>
        )}
      </div>

      {/* Tabs + Actions */}
      <div className="flex-row" style={{ justifyContent: 'space-between', gap: 10 }}>
        <div className="flex-row" style={{ gap: 6 }}>
          <button
            type="button"
            className={`chip ${tab === 'issues' ? 'active' : ''}`}
            onClick={() => {
              setTab('issues');
              setPage(0);
            }}
          >
            <Layers size={13} /> 按问题聚合
          </button>
          <button
            type="button"
            className={`chip ${tab === 'events' ? 'active' : ''}`}
            onClick={() => {
              setTab('events');
              setPage(0);
            }}
          >
            <Bug size={13} /> 全部事件流
          </button>
          <button
            type="button"
            className={`chip ${tab === 'symbols' ? 'active' : ''}`}
            onClick={() => {
              setTab('symbols');
              setPage(0);
            }}
          >
            <FileCode2 size={13} /> 符号表管理 ({config?.stats.total_symbols ?? symbols.length})
          </button>
        </div>

        {tab === 'symbols' && (
          <button type="button" className="btn btn-primary btn-sm" onClick={() => setUploadModalOpen(true)}>
            <Upload size={13} /> 手动上传符号表
          </button>
        )}
      </div>

      {/* Filter Bar */}
      {tab !== 'symbols' && (
        <div className="card-box" style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 12 }}>
          <div className="flex-row" style={{ justifyContent: 'space-between', gap: 10 }}>
            <div className="flex-row" style={{ gap: 6 }}>
              <span className="muted-sm">平台：</span>
              {PLATFORM_CHIPS.map((c) => (
                <button
                  key={c.id}
                  type="button"
                  className={`chip ${platformChip === c.id ? 'active' : ''}`}
                  onClick={() => {
                    setPlatformChip(c.id);
                    setPage(0);
                  }}
                >
                  {c.label}
                </button>
              ))}
            </div>

            <div className="flex-row" style={{ gap: 6 }}>
              {KIND_CHIPS.map((k) => (
                <button
                  key={k.id}
                  type="button"
                  className={`chip ${kindChip === k.id ? 'active' : ''}`}
                  onClick={() => {
                    setKindChip(k.id);
                    setPage(0);
                  }}
                >
                  {k.label}
                </button>
              ))}
              <CustomSelect
                compact
                value={selectedRelease}
                onChange={(val) => {
                  setSelectedRelease(val);
                  setPage(0);
                }}
                options={releaseOptions}
                minMenuWidth={200}
                style={{ minWidth: 180 }}
              />
            </div>
          </div>

          <div className="flex-row" style={{ justifyContent: 'space-between', gap: 10 }}>
            <div className="flex-row" style={{ gap: 6 }}>
              <Calendar size={14} className="muted" />
              <span className="muted-sm">日期：</span>
              {(
                [
                  { id: 'all', label: '全部日期' },
                  { id: 'today', label: '今天' },
                  { id: '3d', label: '近 3 天' },
                  { id: '7d', label: '近 7 天' },
                  { id: '30d', label: '近 30 天' },
                ] as const
              ).map((p) => (
                <button
                  key={p.id}
                  type="button"
                  className={`chip ${datePreset === p.id ? 'active' : ''}`}
                  onClick={() => applyDatePreset(p.id)}
                >
                  {p.label}
                </button>
              ))}
              <input
                type="date"
                className="input"
                style={{ width: 140, padding: '5px 8px', fontSize: 12.5 }}
                value={dateFrom}
                max={dateTo || undefined}
                onChange={(e) => {
                  setDatePreset('custom');
                  setDateFrom(e.target.value);
                  setPage(0);
                }}
              />
              <span className="muted-sm">至</span>
              <input
                type="date"
                className="input"
                style={{ width: 140, padding: '5px 8px', fontSize: 12.5 }}
                value={dateTo}
                min={dateFrom || undefined}
                onChange={(e) => {
                  setDatePreset('custom');
                  setDateTo(e.target.value);
                  setPage(0);
                }}
              />
            </div>

            <div className="flex-row" style={{ gap: 8, flex: 1, justifyContent: 'flex-end', minWidth: 240 }}>
              {fingerprintFilter && (
                <span className="tag accent">
                  分组: {fingerprintFilter}
                  <button
                    type="button"
                    style={{ background: 'none', border: 'none', color: 'inherit', cursor: 'pointer', padding: '0 2px' }}
                    onClick={() => setFingerprintFilter('')}
                    title="取消分组筛选"
                  >
                    <X size={11} />
                  </button>
                </span>
              )}
              <form
                className="search-pill"
                style={{ maxWidth: 320, padding: '5px 12px' }}
                onSubmit={(e) => {
                  e.preventDefault();
                  setActiveKeyword(keywordInput.trim());
                  setPage(0);
                }}
              >
                <Search size={14} className="muted" />
                <input
                  type="search"
                  style={{ fontSize: 13 }}
                  placeholder="搜索异常、函数名、设备或事件 ID..."
                  value={keywordInput}
                  onChange={(e) => setKeywordInput(e.target.value)}
                />
              </form>
              {hasFilters && (
                <button type="button" className="btn btn-sm" onClick={resetFilters}>
                  <RotateCcw size={13} /> 重置
                </button>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Main Content Table */}
      <div className="card-box" style={{ padding: 16 }}>
        {loading && ((tab === 'issues' && issues.length === 0) || (tab === 'events' && events.length === 0) || (tab === 'symbols' && symbols.length === 0)) ? (
          <TableSkeleton rows={6} />
        ) : tab === 'issues' ? (
          issues.length === 0 ? (
            <div className="empty-state">
              <Bug size={28} />
              <div style={{ fontSize: 14, color: 'var(--text-secondary)' }}>暂无匹配的崩溃问题分组</div>
              <div className="muted-sm">
                {hasFilters ? '可尝试放宽筛选条件' : '当构建配置了 SENTRY_DSN 且客户端捕获异常或崩溃时，会自动汇总到这里'}
              </div>
            </div>
          ) : (
            <div className="table-wrap">
              <table className="data-table">
                <thead>
                  <tr>
                    <th>异常问题 / 触发位置</th>
                    <th>平台 / 类型</th>
                    <th>次数 / 设备</th>
                    <th>最近发生</th>
                    <th>最新版本</th>
                    <th style={{ textAlign: 'right' }}>操作</th>
                  </tr>
                </thead>
                <tbody>
                  {issues.map((item) => (
                    <tr key={item.fingerprint}>
                      <td style={{ maxWidth: 420 }}>
                        <div className="flex-row" style={{ gap: 6 }}>
                          <span className={levelTagClass(item.level)}>{item.level}</span>
                          <span style={{ fontWeight: 600 }}>{item.title}</span>
                          {item.symbolicated && (
                            <span className="tag accent" title="包含已符号化堆栈">
                              <Sparkles size={10} /> 已还原
                            </span>
                          )}
                        </div>
                        {item.subtitle && (
                          <div className="muted-sm" style={{ marginTop: 3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }} title={item.subtitle}>
                            {item.subtitle}
                          </div>
                        )}
                        {item.culprit && (
                          <div className="muted-sm" style={{ fontFamily: 'var(--font-mono)', fontSize: 11.5, marginTop: 2, color: 'var(--accent)' }}>
                            {item.culprit}
                          </div>
                        )}
                      </td>
                      <td style={{ whiteSpace: 'nowrap' }}>
                        <div className="flex-row" style={{ gap: 6 }}>
                          <PlatformIcon platform={item.platform} />
                          <span className="tag">{PLATFORM_LABELS[item.platform] || item.platform}</span>
                          {item.is_native && (
                            <span className="tag danger">
                              <Cpu size={10} /> 原生崩溃
                            </span>
                          )}
                        </div>
                      </td>
                      <td style={{ whiteSpace: 'nowrap', fontVariantNumeric: 'tabular-nums' }}>
                        <div style={{ fontWeight: 600 }}>{item.event_count} 次</div>
                        <div className="muted-sm" style={{ fontSize: 11.5 }}>
                          {item.device_count} 台设备
                        </div>
                      </td>
                      <td style={{ whiteSpace: 'nowrap' }}>
                        <div>{formatRelativeTime(item.last_seen_at)}</div>
                        <div className="muted-sm" style={{ fontSize: 11 }}>
                          {item.latest_device || '-'}
                        </div>
                      </td>
                      <td style={{ fontFamily: 'var(--font-mono)', fontSize: 12 }}>
                        {item.latest_release || '-'}
                      </td>
                      <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                        <div className="flex-row" style={{ justifyContent: 'flex-end', gap: 6 }}>
                          <button
                            type="button"
                            className="btn btn-sm"
                            onClick={() => void handleOpenDetail(item.latest_event_id)}
                          >
                            {detailLoadingId === item.latest_event_id ? <Loader2 size={13} className="spin" /> : <Eye size={13} />} 最新详情
                          </button>
                          <button
                            type="button"
                            className="btn btn-sm"
                            onClick={() => {
                              setFingerprintFilter(item.fingerprint);
                              setTab('events');
                              setPage(0);
                            }}
                          >
                            事件流 ({item.event_count})
                          </button>
                          <button
                            type="button"
                            className="btn btn-danger btn-icon btn-sm"
                            style={{ width: 30, height: 30, padding: 0 }}
                            title="删除整个分组"
                            onClick={() => void handleDeleteIssue(item.fingerprint)}
                          >
                            <Trash2 size={13} />
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : tab === 'events' ? (
          events.length === 0 ? (
            <div className="empty-state">
              <Bug size={28} />
              <div style={{ fontSize: 14, color: 'var(--text-secondary)' }}>暂无匹配的崩溃事件</div>
            </div>
          ) : (
            <div className="table-wrap">
              <table className="data-table">
                <thead>
                  <tr>
                    <th>ID / 时间</th>
                    <th>设备 / 平台</th>
                    <th>版本 / Dist</th>
                    <th>异常摘要 / 位置</th>
                    <th style={{ textAlign: 'right' }}>操作</th>
                  </tr>
                </thead>
                <tbody>
                  {events.map((item) => (
                    <tr key={item.id}>
                      <td style={{ whiteSpace: 'nowrap' }}>
                        <button
                          type="button"
                          className="chip"
                          style={{ fontFamily: 'var(--font-mono)', fontSize: 12, padding: '2px 8px' }}
                          onClick={() => void handleCopy(item.event_id, 'Event ID')}
                          title={`完整 Event ID: ${item.event_id}`}
                        >
                          {item.id} <Copy size={10} />
                        </button>
                        <div className="muted-sm" style={{ fontSize: 11.5, marginTop: 3 }}>
                          {formatDateTime(item.occurred_at)}
                        </div>
                      </td>
                      <td>
                        <div className="flex-row" style={{ gap: 6 }}>
                          <PlatformIcon platform={item.platform} isTv={item.is_tv} />
                          <span style={{ fontWeight: 600 }}>{item.device_name || '未知设备'}</span>
                          {item.is_tv && <span className="tag accent">TV</span>}
                        </div>
                        <div className="muted-sm" style={{ fontSize: 11.5, marginTop: 2 }}>
                          {PLATFORM_LABELS[item.platform] || item.platform}
                          {item.os_version ? ` · ${item.os_version}` : ''}
                        </div>
                      </td>
                      <td style={{ fontFamily: 'var(--font-mono)', fontSize: 12 }}>
                        <div>{item.release || item.app_version || '-'}</div>
                        {item.dist && <div className="muted-sm">{item.dist}</div>}
                      </td>
                      <td style={{ maxWidth: 400 }}>
                        <div className="flex-row" style={{ gap: 6 }}>
                          <span className={levelTagClass(item.level)}>{item.level}</span>
                          {item.is_native && <span className="tag danger">原生</span>}
                          {item.symbolicated && <span className="tag accent">已还原</span>}
                          <span style={{ fontWeight: 600 }}>{item.title}</span>
                        </div>
                        {item.culprit && (
                          <div className="muted-sm" style={{ fontFamily: 'var(--font-mono)', fontSize: 11.5, marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                            {item.culprit}
                          </div>
                        )}
                      </td>
                      <td style={{ textAlign: 'right', whiteSpace: 'nowrap' }}>
                        <div className="flex-row" style={{ justifyContent: 'flex-end', gap: 6 }}>
                          <button
                            type="button"
                            className="btn btn-sm"
                            disabled={detailLoadingId === item.id}
                            onClick={() => void handleOpenDetail(item.id)}
                          >
                            {detailLoadingId === item.id ? <Loader2 size={13} className="spin" /> : <Eye size={13} />} 详情
                          </button>
                          <button
                            type="button"
                            className="btn btn-danger btn-icon btn-sm"
                            style={{ width: 30, height: 30, padding: 0 }}
                            onClick={() => void handleDeleteEvent(item.id)}
                          >
                            <Trash2 size={13} />
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : symbols.length === 0 ? (
          <div className="empty-state">
            <FileCode2 size={28} />
            <div style={{ fontSize: 14, color: 'var(--text-secondary)' }}>尚未上传调试符号表</div>
            <div className="muted-sm">
              配置 CI Secret 后每次 Release 构建会自动上传各平台 `--split-debug-info` `.symbols` 与混淆映射表，也可手动上传。
            </div>
          </div>
        ) : (
          <div className="table-wrap">
            <table className="data-table">
              <thead>
                <tr>
                  <th>文件名</th>
                  <th>版本 / Dist</th>
                  <th>类型 / 架构</th>
                  <th>Debug ID / Code ID</th>
                  <th>大小 / 上传时间</th>
                  <th style={{ textAlign: 'right' }}>操作</th>
                </tr>
              </thead>
              <tbody>
                {symbols.map((sym) => (
                  <tr key={sym.id}>
                    <td style={{ fontFamily: 'var(--font-mono)', fontWeight: 600, fontSize: 12.5 }}>{sym.filename}</td>
                    <td style={{ fontFamily: 'var(--font-mono)', fontSize: 12 }}>
                      <div>{sym.release || '-'}</div>
                      {sym.dist && <div className="muted-sm">{sym.dist}</div>}
                    </td>
                    <td>
                      <div className="flex-row" style={{ gap: 6 }}>
                        <span className="tag accent">{sym.kind}</span>
                        {sym.arch && <span className="tag">{sym.arch}</span>}
                        {sym.platform && <span className="tag">{sym.platform}</span>}
                      </div>
                    </td>
                    <td style={{ fontFamily: 'var(--font-mono)', fontSize: 11.5 }}>
                      <div>{sym.debug_id || '-'}</div>
                      {sym.code_id && sym.code_id !== sym.debug_id && (
                        <div className="muted-sm">{sym.code_id.slice(0, 24)}...</div>
                      )}
                    </td>
                    <td style={{ whiteSpace: 'nowrap', fontSize: 12 }}>
                      <div>{formatBytes(sym.size_bytes)}</div>
                      <div className="muted-sm">{formatDateTime(sym.created_at)}</div>
                    </td>
                    <td style={{ textAlign: 'right' }}>
                      <button
                        type="button"
                        className="btn btn-danger btn-icon btn-sm"
                        style={{ width: 30, height: 30, padding: 0 }}
                        onClick={() => void handleDeleteSymbol(sym)}
                      >
                        <Trash2 size={13} />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        {tab !== 'symbols' && total > PAGE_SIZE && (
          <div className="flex-row" style={{ justifyContent: 'space-between', marginTop: 14, paddingTop: 12, borderTop: '1px solid var(--border-subtle)' }}>
            <span className="muted-sm">
              第 {page + 1} / {totalPages} 页 · 共 {total} 条
            </span>
            <div className="flex-row" style={{ gap: 8 }}>
              <button type="button" className="btn btn-sm" disabled={page === 0 || loading} onClick={() => setPage((p) => Math.max(0, p - 1))}>
                <ChevronLeft size={14} /> 上一页
              </button>
              <button
                type="button"
                className="btn btn-sm"
                disabled={page + 1 >= totalPages || loading}
                onClick={() => setPage((p) => p + 1)}
              >
                下一页 <ChevronRight size={14} />
              </button>
            </div>
          </div>
        )}
      </div>

      {/* Crash Detail Modal */}
      {detailModal && (
        <ModalBackdrop onClose={() => setDetailModal(null)}>
          <div className="modal-panel" style={{ maxWidth: 980 }}>
            <div className="modal-header">
              <div className="flex-row" style={{ gap: 8, flexWrap: 'wrap' }}>
                <h3>{detailModal.title}</h3>
                <button
                  type="button"
                  className="chip active"
                  style={{ fontFamily: 'var(--font-mono)', fontSize: 12 }}
                  onClick={() => void handleCopy(detailModal.event_id, 'Event ID')}
                  title="点击复制完整 Sentry Event ID"
                >
                  {detailModal.id} <Copy size={11} />
                </button>
                <span className={levelTagClass(detailModal.level)}>{detailModal.level}</span>
                {detailModal.is_native && <span className="tag danger">原生崩溃</span>}
                {detailModal.symbolicated && (
                  <span className="tag accent">
                    <Sparkles size={11} /> 已符号化
                  </span>
                )}
              </div>
              <button type="button" className="btn btn-icon btn-sm" onClick={() => setDetailModal(null)}>
                <X size={15} />
              </button>
            </div>

            <div className="modal-body" style={{ gap: 12 }}>
              {detailModal.subtitle && (
                <div
                  className="card-box"
                  style={{ padding: '10px 12px', fontFamily: 'var(--font-mono)', fontSize: 12.5, color: 'var(--danger)', wordBreak: 'break-word' }}
                >
                  {detailModal.subtitle}
                </div>
              )}

              <div
                className="card-box"
                style={{
                  padding: '12px 14px',
                  display: 'grid',
                  gridTemplateColumns: 'repeat(auto-fit, minmax(170px, 1fr))',
                  gap: 10,
                  fontSize: 12.5,
                }}
              >
                <div>
                  <div className="muted-sm">设备 / 系统</div>
                  <div style={{ fontWeight: 600, marginTop: 2 }}>
                    {detailModal.device_name || '-'} ({PLATFORM_LABELS[detailModal.platform] || detailModal.platform})
                  </div>
                  {detailModal.os_version && <div className="muted-sm">{detailModal.os_version}</div>}
                </div>
                <div>
                  <div className="muted-sm">Release / Dist</div>
                  <div style={{ fontFamily: 'var(--font-mono)', marginTop: 2 }}>{detailModal.release || '-'}</div>
                  {detailModal.dist && <div className="muted-sm">{detailModal.dist}</div>}
                </div>
                <div>
                  <div className="muted-sm">发生时间 / IP</div>
                  <div style={{ marginTop: 2 }}>{formatDateTime(detailModal.occurred_at)}</div>
                  <div className="muted-sm">{detailModal.client_ip || '-'}</div>
                </div>
                <div>
                  <div className="muted-sm">分组 Fingerprint</div>
                  <div style={{ fontFamily: 'var(--font-mono)', marginTop: 2 }}>{detailModal.fingerprint}</div>
                  {detailModal.symbol_debug_ids && (
                    <div className="muted-sm" style={{ fontSize: 11 }}>sym: {detailModal.symbol_debug_ids}</div>
                  )}
                </div>
              </div>

              <div className="flex-row" style={{ justifyContent: 'space-between', gap: 10 }}>
                <div className="flex-row" style={{ gap: 6 }}>
                  {(
                    [
                      { id: 'stack', label: '调用栈' },
                      { id: 'breadcrumbs', label: `面包屑 (${detailModal.parsed.breadcrumbs?.length || 0})` },
                      { id: 'context', label: '上下文与标签' },
                      { id: 'raw', label: '原始 JSON' },
                    ] as const
                  ).map((t) => (
                    <button
                      key={t.id}
                      type="button"
                      className={`chip ${detailTab === t.id ? 'active' : ''}`}
                      onClick={() => setDetailTab(t.id)}
                    >
                      {t.label}
                    </button>
                  ))}
                </div>

                <div className="flex-row" style={{ gap: 8 }}>
                  {detailTab === 'stack' && (
                    <button type="button" className="btn btn-sm" onClick={() => setShowRawFrames((v) => !v)}>
                      {showRawFrames ? '隐藏原始地址' : '显示原始地址'}
                    </button>
                  )}
                  <button type="button" className="btn btn-sm" disabled={resymbolicating} onClick={() => void handleResymbolicate()}>
                    {resymbolicating ? <Loader2 size={13} className="spin" /> : <Sparkles size={13} />} 重新符号化
                  </button>
                </div>
              </div>

              {detailTab === 'stack' && (
                <div style={{ maxHeight: '48vh', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 12 }}>
                  {(detailModal.parsed.exceptions || []).map((ex, i) => (
                    <div key={i} className="card-box" style={{ padding: 12 }}>
                      <div className="flex-row" style={{ justifyContent: 'space-between', marginBottom: 8 }}>
                        <span style={{ fontWeight: 700, fontSize: 13 }}>
                          {ex.type}
                          {ex.mechanism_type ? ` (${ex.mechanism_type})` : ''}
                        </span>
                        <span className="tag">{ex.handled ? '已捕获异常' : '未捕获 / 致命'}</span>
                      </div>
                      {renderFrameList(ex.frames, '此异常未附带调用栈')}
                    </div>
                  ))}
                  {(detailModal.parsed.threads || [])
                    .filter((th) => th.crashed || (th.frames && th.frames.length > 0 && !(detailModal.parsed.exceptions || []).length))
                    .map((th, i) => (
                      <div key={i} className="card-box" style={{ padding: 12 }}>
                        <div className="flex-row" style={{ justifyContent: 'space-between', marginBottom: 8 }}>
                          <span style={{ fontWeight: 700, fontSize: 13 }}>
                            线程 {th.id || '-'} {th.name ? `· ${th.name}` : ''}
                          </span>
                          {th.crashed && <span className="tag danger">崩溃线程</span>}
                        </div>
                        {renderFrameList(th.frames, '无栈帧')}
                      </div>
                    ))}
                  {!(detailModal.parsed.exceptions || []).length && !(detailModal.parsed.threads || []).length && (
                    <div className="empty-state">
                      <ShieldAlert size={24} />
                      <div className="muted-sm">此事件没有附带异常或线程堆栈（可能是纯消息事件或启动失败报告）</div>
                    </div>
                  )}
                </div>
              )}

              {detailTab === 'breadcrumbs' && (
                <div className="log-terminal" style={{ height: '48vh' }}>
                  {!(detailModal.parsed.breadcrumbs || []).length ? (
                    <div className="empty-state" style={{ height: '100%' }}>
                      <div className="muted-sm">未记录面包屑</div>
                    </div>
                  ) : (
                    detailModal.parsed.breadcrumbs!.map((b, idx) => (
                      <div
                        key={idx}
                        style={{
                          display: 'grid',
                          gridTemplateColumns: '140px 100px 1fr',
                          gap: 8,
                          padding: '4px 6px',
                          borderBottom: '1px solid rgba(255,255,255,0.04)',
                          fontSize: 12,
                        }}
                      >
                        <span className="muted-sm">{b.timestamp ? formatDateTime(b.timestamp) : '-'}</span>
                        <span style={{ color: 'var(--accent)' }}>{b.category || b.type || 'log'}</span>
                        <span style={{ whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>
                          {b.message || ''}
                          {b.data && Object.keys(b.data).length > 0 ? ` ${JSON.stringify(b.data)}` : ''}
                        </span>
                      </div>
                    ))
                  )}
                </div>
              )}

              {detailTab === 'context' && (
                <div style={{ maxHeight: '48vh', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 12 }}>
                  <div className="card-box" style={{ padding: 12 }}>
                    <div style={{ fontWeight: 600, marginBottom: 8 }}>Tags</div>
                    <div className="flex-row" style={{ gap: 6, flexWrap: 'wrap' }}>
                      {Object.entries(detailModal.parsed.tags || {}).length === 0 ? (
                        <span className="muted-sm">无标签</span>
                      ) : (
                        Object.entries(detailModal.parsed.tags || {}).map(([k, v]) => (
                          <span key={k} className="tag" style={{ fontFamily: 'var(--font-mono)' }}>
                            {k}={v}
                          </span>
                        ))
                      )}
                    </div>
                  </div>
                  <div className="card-box" style={{ padding: 12 }}>
                    <div style={{ fontWeight: 600, marginBottom: 8 }}>Contexts</div>
                    <pre className="log-terminal" style={{ margin: 0, maxHeight: 260, overflow: 'auto', fontSize: 12 }}>
                      {JSON.stringify(detailModal.parsed.contexts || {}, null, 2)}
                    </pre>
                  </div>
                  {(detailModal.parsed.debug_images || []).length > 0 && (
                    <div className="card-box" style={{ padding: 12 }}>
                      <div style={{ fontWeight: 600, marginBottom: 8 }}>Debug Images</div>
                      <pre className="log-terminal" style={{ margin: 0, maxHeight: 220, overflow: 'auto', fontSize: 12 }}>
                        {JSON.stringify(detailModal.parsed.debug_images, null, 2)}
                      </pre>
                    </div>
                  )}
                </div>
              )}

              {detailTab === 'raw' && (
                <pre className="log-terminal" style={{ margin: 0, height: '48vh', overflow: 'auto', fontSize: 12 }}>
                  {prettyRawJSON}
                </pre>
              )}
            </div>

            <div className="modal-footer" style={{ justifyContent: 'space-between' }}>
              <button type="button" className="btn btn-danger btn-sm" onClick={() => void handleDeleteEvent(detailModal.id)}>
                <Trash2 size={14} /> 删除
              </button>
              <div className="flex-row" style={{ gap: 8 }}>
                <button
                  type="button"
                  className="btn btn-sm"
                  onClick={() => void handleCopy(formatStackText(detailModal), '堆栈文本')}
                >
                  <Copy size={14} /> 复制堆栈
                </button>
                <button type="button" className="btn btn-sm" onClick={() => handleDownloadRaw(detailModal)}>
                  <Download size={14} /> 下载 JSON
                </button>
                <button type="button" className="btn btn-primary btn-sm" onClick={() => setDetailModal(null)}>
                  关闭
                </button>
              </div>
            </div>
          </div>
        </ModalBackdrop>
      )}

      {/* Prune Modal */}
      {pruneModalOpen && (
        <ModalBackdrop onClose={() => !pruning && setPruneModalOpen(false)}>
          <div className="modal-panel" style={{ maxWidth: 460 }}>
            <div className="modal-header">
              <h3>批量清理崩溃记录</h3>
              <button type="button" className="btn btn-icon btn-sm" onClick={() => !pruning && setPruneModalOpen(false)}>
                <X size={15} />
              </button>
            </div>
            <div className="modal-body" style={{ gap: 10 }}>
              <p style={{ margin: 0, fontSize: 13.5, color: 'var(--text-secondary)', lineHeight: 1.6 }}>
                选择要清理的历史崩溃事件范围（此操作不可恢复，不会删除已上传的符号表）。
              </p>
              <button
                type="button"
                className="btn"
                disabled={pruning}
                style={{ justifyContent: 'space-between' }}
                onClick={() => void handlePrune({ older_than_days: 30 }, '确定清理 30 天前的崩溃事件吗？')}
              >
                <span>清理 30 天前的事件</span>
                <span className="muted-sm">保留近 30 天</span>
              </button>
              <button
                type="button"
                className="btn"
                disabled={pruning}
                style={{ justifyContent: 'space-between' }}
                onClick={() => void handlePrune({ older_than_days: 7 }, '确定清理 7 天前的崩溃事件吗？')}
              >
                <span>清理 7 天前的事件</span>
                <span className="muted-sm">保留近 7 天</span>
              </button>
              {selectedRelease && (
                <button
                  type="button"
                  className="btn"
                  disabled={pruning}
                  style={{ justifyContent: 'space-between' }}
                  onClick={() =>
                    void handlePrune({ release: selectedRelease }, `确定清理版本「${selectedRelease}」的全部崩溃事件吗？`)
                  }
                >
                  <span>清理当前版本</span>
                  <span className="muted-sm">{selectedRelease}</span>
                </button>
              )}
              <button
                type="button"
                className="btn btn-danger"
                disabled={pruning}
                style={{ justifyContent: 'space-between' }}
                onClick={() => void handlePrune({ all: true }, '确认清空全部崩溃事件吗？此操作不可恢复！')}
              >
                <span>清空全部崩溃事件</span>
                <span style={{ fontSize: 12 }}>不可恢复</span>
              </button>
            </div>
          </div>
        </ModalBackdrop>
      )}

      {/* Manual Symbol Upload Modal */}
      {uploadModalOpen && (
        <ModalBackdrop onClose={() => !uploadingSymbol && setUploadModalOpen(false)}>
          <form className="modal-panel" style={{ maxWidth: 480 }} onSubmit={(e) => void handleUploadSymbolSubmit(e)}>
            <div className="modal-header">
              <h3>手动上传符号表</h3>
              <button type="button" className="btn btn-icon btn-sm" onClick={() => !uploadingSymbol && setUploadModalOpen(false)}>
                <X size={15} />
              </button>
            </div>
            <div className="modal-body" style={{ gap: 12 }}>
              <div>
                <label className="muted-sm" style={{ display: 'block', marginBottom: 4 }}>
                  符号文件（*.symbols / obfuscation.map.json / DWARF）
                </label>
                <input
                  type="file"
                  className="input"
                  required
                  onChange={(e) => setSymFile(e.target.files?.[0] || null)}
                />
              </div>
              <div>
                <label className="muted-sm" style={{ display: 'block', marginBottom: 4 }}>
                  Release（例如 dsplay@2.26.45+92b2f6a，可选）
                </label>
                <input
                  type="text"
                  className="input"
                  placeholder="dsplay@2.26.45+92b2f6a"
                  value={symRelease}
                  onChange={(e) => setSymRelease(e.target.value)}
                />
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
                <div>
                  <label className="muted-sm" style={{ display: 'block', marginBottom: 4 }}>Dist（可选）</label>
                  <input
                    type="text"
                    className="input"
                    placeholder="github-android-apk"
                    value={symDist}
                    onChange={(e) => setSymDist(e.target.value)}
                  />
                </div>
                <div>
                  <label className="muted-sm" style={{ display: 'block', marginBottom: 4 }}>平台（可选）</label>
                  <input
                    type="text"
                    className="input"
                    placeholder="android / windows / macos"
                    value={symPlatform}
                    onChange={(e) => setSymPlatform(e.target.value)}
                  />
                </div>
              </div>
              <div>
                <label className="muted-sm" style={{ display: 'block', marginBottom: 4 }}>架构（留空自动从 ELF/Mach-O 识别）</label>
                <input
                  type="text"
                  className="input"
                  placeholder="arm64 / x64 / armeabi-v7a"
                  value={symArch}
                  onChange={(e) => setSymArch(e.target.value)}
                />
              </div>
            </div>
            <div className="modal-footer">
              <button type="button" className="btn btn-sm" disabled={uploadingSymbol} onClick={() => setUploadModalOpen(false)}>
                取消
              </button>
              <button type="submit" className="btn btn-primary btn-sm" disabled={!symFile || uploadingSymbol}>
                {uploadingSymbol ? <Loader2 size={13} className="spin" /> : <Upload size={13} />} 上传并解析
              </button>
            </div>
          </form>
        </ModalBackdrop>
      )}
    </div>
  );
};
