import React, { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  Activity,
  ArrowRight,
  Clock,
  Film,
  Globe,
  HardDrive,
  Laptop,
  Lock,
  MonitorSmartphone,
  RefreshCw,
  ShieldCheck,
  Smartphone,
  Tablet,
  Tv,
  BookmarkCheck,
} from 'lucide-react';
import { formatBytes, formatDateTime, formatRelativeTime } from '../../api/client';
import { userApi } from '../../api/userClient';
import { CardListSkeleton } from '../../components/Skeletons';
import { useApp } from '../../contexts/AppContext';
import { useUser } from '../../contexts/UserContext';
import type { AccountOverview, DeviceView, OverviewActivityItem } from '../../types';
import { DEVICE_CLASS_LABELS } from '../../utils/userPerms';

const LIST_KIND_LABELS: Record<string, string> = {
  collection: '合集',
  watchlist: '想看',
  custom: '自定义',
};

const ACTIVITY_KIND_LABELS: Record<string, string> = {
  media: '影视作品',
  mount: '挂载源',
  range: '扫描范围',
  folder: '目录选择',
  credential: '同步凭据',
  iptv: 'IPTV 直播源',
  connection: '媒体服务连接',
  progress: '观看进度',
  favorite: '收藏夹',
  list: '片单 / 合集',
  kv: '偏好配置 KV',
};

function DeviceIcon({ deviceClass }: { deviceClass?: string }) {
  switch (deviceClass) {
    case 'phone':
      return <Smartphone size={15} />;
    case 'tablet':
      return <Tablet size={15} />;
    case 'tv':
      return <Tv size={15} />;
    case 'desktop':
      return <Laptop size={15} />;
    default:
      return <Globe size={15} />;
  }
}

function SyncStatusBadge({ dev }: { dev: DeviceView }) {
  if (dev.sync_status === 'web') {
    return <span className="tag">网页面板</span>;
  }
  if (dev.sync_status === 'synced') {
    return (
      <span className="tag success">
        <span className="status-dot live" /> 已同步最新
      </span>
    );
  }
  if (dev.sync_status === 'behind') {
    const totalPending = (dev.pending_library_records || 0) + (dev.pending_state_changes || 0);
    return (
      <span className="tag gold" title={`待拉取媒体记录 ${dev.pending_library_records} 条，个人状态变更 ${dev.pending_state_changes} 条`}>
        <span className="status-dot warn" /> 落后 {totalPending} 条
      </span>
    );
  }
  return <span className="tag">尚未同步</span>;
}

function describeActivity(item: OverviewActivityItem): string {
  const kindLabel = ACTIVITY_KIND_LABELS[item.kind] || item.kind;
  const action = item.op === 'delete' ? '删除' : item.category === 'library' ? '上传/更新' : '同步';
  if (item.category === 'library' && item.kind === 'media' && (item.source_count || 0) > 0) {
    return `${action} ${item.count} 条${kindLabel}（含 ${item.source_count} 个文件）`;
  }
  return `${action} ${item.count} 条${kindLabel}`;
}

export const UserOverviewPage: React.FC = () => {
  const { toast } = useApp();
  const { principal } = useUser();
  const [overview, setOverview] = useState<AccountOverview | null>(null);
  const [loading, setLoading] = useState(true);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const res = await userApi.overview();
      setOverview(res.overview);
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setLoading(false);
    }
  }, [toast]);

  useEffect(() => {
    void load();
  }, [load]);

  const acc = overview?.account;
  const lib = overview?.library;
  const state = overview?.personal_state;
  const sync = overview?.sync;
  const devices = overview?.devices || [];
  const activities = overview?.recent_activity || [];

  const sourceQuotaMax = Math.max(1, lib?.quota_max_sources || 20);
  const sourceQuotaPct = Math.min(100, Math.round(((lib?.mount_count || 0) / sourceQuotaMax) * 100));
  const fileQuotaMax = Math.max(1, lib?.quota_max_files || 200000);
  const fileQuotaPct = Math.min(100, Math.round(((lib?.file_count || 0) / fileQuotaMax) * 100));

  const listKindEntries = Object.entries(state?.lists_by_kind || {}).filter(([, v]) => v > 0);
  const kvNamespaceEntries = Object.entries(state?.kv_namespaces || {}).sort((a, b) => b[1] - a[1]);

  return (
    <div className="page-stack">
      <div className="page-header">
        <div>
          <div className="flex-row" style={{ gap: 10, flexWrap: 'wrap' }}>
            <h1 className="page-title">{acc?.nickname || principal?.nickname || '我的账号'}</h1>
            {acc?.e2ee_enabled && (
              <span className="tag success">
                <Lock size={11} /> 端到端加密已启用
              </span>
            )}
            {acc?.has_recovery_key && (
              <span className="tag accent">
                <ShieldCheck size={11} /> 已配置恢复密钥
              </span>
            )}
          </div>
          <p className="page-subtitle">
            账号 {acc?.username || '-'} · ID{' '}
            <span style={{ fontFamily: 'var(--font-mono)' }}>{acc?.account_id || principal?.account_id}</span>
            {acc?.created_at ? ` · 注册于 ${formatDateTime(acc.created_at)}` : ''}
          </p>
        </div>
        <button type="button" className="btn" onClick={() => void load()} disabled={loading}>
          <RefreshCw size={15} className={loading ? 'spin' : ''} />
          刷新状态
        </button>
      </div>

      {loading && !overview ? (
        <CardListSkeleton count={4} />
      ) : (
        overview && lib && state && sync && (
          <>
            {/* Top 4 KPI Cards */}
            <div className="kpi-grid">
              <div className="kpi-card">
                <div className="kpi-head">
                  <span className="kpi-label">已同步影视作品</span>
                  <span className="kpi-icon">
                    <Film size={17} />
                  </span>
                </div>
                <div className="kpi-value">{lib.media_count.toLocaleString()}</div>
                <div className="kpi-meta">
                  <span>{lib.file_count.toLocaleString()} 个文件源</span>
                  <span>·</span>
                  <span>{lib.mount_count} 个挂载源</span>
                </div>
              </div>

              <div className="kpi-card">
                <div className="kpi-head">
                  <span className="kpi-label">观看进度与个人数据</span>
                  <span className="kpi-icon plum">
                    <BookmarkCheck size={17} />
                  </span>
                </div>
                <div className="kpi-value">{state.watch_progress_total.toLocaleString()}</div>
                <div className="kpi-meta">
                  <span>{state.watched_count} 已看</span>
                  <span>·</span>
                  <span>{state.in_progress_count} 在看</span>
                  <span>·</span>
                  <span>{state.favorites_count} 收藏</span>
                  <span>·</span>
                  <span>{state.lists_total} 片单</span>
                </div>
              </div>

              <div className="kpi-card">
                <div className="kpi-head">
                  <span className="kpi-label">最近一次同步</span>
                  <span className="kpi-icon success">
                    <Clock size={17} />
                  </span>
                </div>
                <div className="kpi-value" style={{ fontSize: sync.last_sync_at ? 22 : 20 }}>
                  {sync.last_sync_at ? formatRelativeTime(sync.last_sync_at) : '暂无同步'}
                </div>
                <div className="kpi-meta">
                  <span>{sync.last_sync_at ? formatDateTime(sync.last_sync_at) : '客户端尚未完成首次同步'}</span>
                </div>
              </div>

              <div className="kpi-card">
                <div className="kpi-head">
                  <span className="kpi-label">同步终端设备</span>
                  <span className="kpi-icon warn">
                    <MonitorSmartphone size={17} />
                  </span>
                </div>
                <div className="kpi-value">{sync.devices_client_total}</div>
                <div className="kpi-meta">
                  <span className="tag success">已最新 {sync.devices_synced_count}</span>
                  {sync.devices_behind_count > 0 && (
                    <span className="tag gold">待同步 {sync.devices_behind_count}</span>
                  )}
                  {sync.devices_never_synced_count > 0 && (
                    <span className="tag">未同步 {sync.devices_never_synced_count}</span>
                  )}
                </div>
              </div>
            </div>

            {/* Detail Cards: Library & Personal State */}
            <div className="grid-2">
              {/* Left: Cloud Library Stats */}
              <div className="card-box">
                <div className="card-title-row">
                  <h3 className="card-title">
                    <HardDrive size={16} style={{ color: 'var(--accent)' }} />
                    云端媒体库明细
                  </h3>
                  <span className="tag">Rev #{lib.head_revision}</span>
                </div>

                <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                  <div className="grid-2" style={{ gap: 10 }}>
                    <div className="metric-cell">
                      <span className="metric-cell-label">影视作品 / 文件数</span>
                      <span className="metric-cell-value">{lib.media_count.toLocaleString()}</span>
                      <span className="muted-sm">
                        {lib.file_count.toLocaleString()} 个文件 · {formatBytes(lib.storage_bytes_by_kind.media || 0)}
                      </span>
                    </div>
                    <div className="metric-cell">
                      <span className="metric-cell-label">存储挂载源</span>
                      <span className="metric-cell-value">{lib.mount_count}</span>
                      <span className="muted-sm">
                        范围 {lib.range_count} · 目录 {lib.folder_count}
                      </span>
                    </div>
                    <div className="metric-cell">
                      <span className="metric-cell-label">同步凭据 / 连接</span>
                      <span className="metric-cell-value">{lib.credential_count + lib.connection_count}</span>
                      <span className="muted-sm">
                        凭据 {lib.credential_count} · 媒体服务 {lib.connection_count}
                      </span>
                    </div>
                    <div className="metric-cell">
                      <span className="metric-cell-label">IPTV 直播源</span>
                      <span className="metric-cell-value">{lib.iptv_count}</span>
                      <span className="muted-sm">
                        活跃记录 {lib.active_records_total} · 墓碑 {lib.tombstone_records_total}
                      </span>
                    </div>
                  </div>

                  {/* Quotas */}
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 5 }}>
                      <div className="flex-row" style={{ justifyContent: 'space-between', fontSize: 12.5 }}>
                        <span className="muted">挂载源配额</span>
                        <span>
                          <strong>{lib.mount_count}</strong> / {lib.quota_max_sources} ({sourceQuotaPct}%)
                        </span>
                      </div>
                      <div className="progress-track">
                        <div className="progress-track-fill" style={{ width: `${sourceQuotaPct}%` }} />
                      </div>
                    </div>

                    <div style={{ display: 'flex', flexDirection: 'column', gap: 5 }}>
                      <div className="flex-row" style={{ justifyContent: 'space-between', fontSize: 12.5 }}>
                        <span className="muted">媒体文件配额</span>
                        <span>
                          <strong>{lib.file_count.toLocaleString()}</strong> / {lib.quota_max_files.toLocaleString()} ({fileQuotaPct}%)
                        </span>
                      </div>
                      <div className="progress-track">
                        <div className="progress-track-fill" style={{ width: `${fileQuotaPct}%` }} />
                      </div>
                    </div>
                  </div>

                  <div className="setting-row" style={{ padding: '10px 12px' }}>
                    <div className="setting-row-text">
                      <span className="setting-row-title" style={{ fontSize: 12.5 }}>
                        云端密文占用 {formatBytes(lib.storage_bytes)}
                      </span>
                      <span className="setting-row-desc">
                        {lib.last_updated_at
                          ? `最近媒体库更新：${formatRelativeTime(lib.last_updated_at)}（${formatDateTime(lib.last_updated_at)}）${lib.last_updated_by_device_name ? ` · 来自 ${lib.last_updated_by_device_name}` : ''}`
                          : '媒体记录端到端加密存储，服务端仅统计密文元数据与版本号'}
                      </span>
                    </div>
                  </div>
                </div>
              </div>

              {/* Right: Personal State Stats */}
              <div className="card-box">
                <div className="card-title-row">
                  <h3 className="card-title">
                    <Activity size={16} style={{ color: 'var(--accent)' }} />
                    个人观看与偏好同步
                  </h3>
                  <span className="tag">Seq #{state.latest_change_seq}</span>
                </div>

                <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                  <div className="grid-2" style={{ gap: 10 }}>
                    <div className="metric-cell">
                      <span className="metric-cell-label">观看进度</span>
                      <span className="metric-cell-value">{state.watch_progress_total.toLocaleString()}</span>
                      <span className="muted-sm">
                        已看 {state.watched_count} · 在看 {state.in_progress_count}
                      </span>
                      <span className="muted-sm">
                        最近更新：{formatRelativeTime(state.progress_updated_at)}
                      </span>
                    </div>
                    <div className="metric-cell">
                      <span className="metric-cell-label">收藏夹</span>
                      <span className="metric-cell-value">{state.favorites_count.toLocaleString()}</span>
                      <span className="muted-sm">已收藏作品总数</span>
                      <span className="muted-sm">
                        最近更新：{formatRelativeTime(state.favorites_updated_at)}
                      </span>
                    </div>
                    <div className="metric-cell">
                      <span className="metric-cell-label">片单与合集</span>
                      <span className="metric-cell-value">{state.lists_total.toLocaleString()}</span>
                      <span className="muted-sm">
                        共 {state.list_entries_count} 条目
                        {listKindEntries.length > 0
                          ? `（${listKindEntries.map(([k, n]) => `${LIST_KIND_LABELS[k] || k} ${n}`).join(' · ')}）`
                          : ''}
                      </span>
                      <span className="muted-sm">
                        最近更新：{formatRelativeTime(state.lists_updated_at)}
                      </span>
                    </div>
                    <div className="metric-cell">
                      <span className="metric-cell-label">同步设置 KV</span>
                      <span className="metric-cell-value">{state.kv_count.toLocaleString()}</span>
                      <span className="muted-sm">体积 {formatBytes(state.kv_bytes)}</span>
                      <span className="muted-sm">
                        最近更新：{formatRelativeTime(state.kv_updated_at)}
                      </span>
                    </div>
                  </div>

                  {kvNamespaceEntries.length > 0 && (
                    <div className="flex-row" style={{ gap: 6, flexWrap: 'wrap' }}>
                      <span className="muted-sm">设置分组：</span>
                      {kvNamespaceEntries.map(([ns, cnt]) => (
                        <span key={ns} className="tag">
                          {ns}: {cnt}
                        </span>
                      ))}
                    </div>
                  )}

                  <div className="setting-row" style={{ padding: '10px 12px' }}>
                    <div className="setting-row-text">
                      <span className="setting-row-title" style={{ fontSize: 12.5 }}>
                        个人数据 {formatBytes(state.kv_bytes)} · 账号云端总占用 {formatBytes(sync.total_storage_bytes)}
                      </span>
                      <span className="setting-row-desc">
                        {state.last_played_at
                          ? `最近播放记录：${formatDateTime(state.last_played_at)}`
                          : '暂无播放记录'}
                        {sync.last_state_sync_at
                          ? ` · 状态同步：${formatRelativeTime(sync.last_state_sync_at)}（${formatDateTime(sync.last_state_sync_at)}）`
                          : ''}
                      </span>
                    </div>
                  </div>
                </div>
              </div>
            </div>

            {/* Devices Sync Table */}
            <div className="card-box">
              <div className="card-title-row">
                <h3 className="card-title">
                  <MonitorSmartphone size={16} style={{ color: 'var(--accent)' }} />
                  各设备同步状态 ({devices.length})
                </h3>
                <Link to="/app/devices" className="btn btn-sm">
                  管理设备与会话
                  <ArrowRight size={13} />
                </Link>
              </div>

              {devices.length === 0 ? (
                <div className="empty-state" style={{ padding: '24px 12px' }}>
                  <MonitorSmartphone size={28} style={{ opacity: 0.45 }} />
                  <div className="muted-sm">暂无已登录设备</div>
                </div>
              ) : (
                <div className="table-wrap">
                  <table className="data-table">
                    <thead>
                      <tr>
                        <th>设备</th>
                        <th>同步状态</th>
                        <th>上次同步</th>
                        <th>媒体库同步</th>
                        <th>个人状态同步</th>
                        <th>最近活跃 / 会话</th>
                      </tr>
                    </thead>
                    <tbody>
                      {devices.map((dev) => (
                        <tr key={dev.id}>
                          <td>
                            <div className="flex-row" style={{ gap: 8 }}>
                              <span className="muted"><DeviceIcon deviceClass={dev.device_class} /></span>
                              <div>
                                <div className="flex-row" style={{ gap: 6 }}>
                                  <span style={{ fontWeight: 600 }}>{dev.name || '未命名设备'}</span>
                                  {dev.is_current_device && <span className="tag accent">当前设备</span>}
                                </div>
                                <div className="muted-sm" style={{ fontSize: 12 }}>
                                  {DEVICE_CLASS_LABELS[dev.device_class] || dev.device_class}
                                  {dev.platform ? ` · ${dev.platform}` : ''}
                                  {dev.app_version ? ` · v${dev.app_version}` : ''}
                                </div>
                              </div>
                            </div>
                          </td>
                          <td>
                            <div style={{ display: 'flex', flexDirection: 'column', gap: 4, alignItems: 'flex-start' }}>
                              <SyncStatusBadge dev={dev} />
                              {dev.sync_status === 'behind' && (
                                <span className="muted-sm" style={{ fontSize: 11.5 }}>
                                  媒体库差 {dev.pending_library_records} · 状态差 {dev.pending_state_changes}
                                </span>
                              )}
                            </div>
                          </td>
                          <td>
                            {dev.device_class === 'web' ? (
                              <span className="muted-sm">仅网页访问</span>
                            ) : dev.last_sync_at ? (
                              <div>
                                <div style={{ fontWeight: 600, fontSize: 13 }}>{formatRelativeTime(dev.last_sync_at)}</div>
                                <div className="muted-sm" style={{ fontSize: 11.5 }}>{formatDateTime(dev.last_sync_at)}</div>
                              </div>
                            ) : (
                              <span className="muted-sm">从未同步</span>
                            )}
                          </td>
                          <td>
                            {dev.device_class === 'web' ? (
                              <span className="muted-sm">-</span>
                            ) : (
                              <div style={{ fontSize: 12 }}>
                                <div>
                                  Rev <strong>#{dev.last_library_revision}</strong> / #{dev.library_head_revision}
                                </div>
                                <div className="muted-sm" style={{ fontSize: 11.5 }}>
                                  拉取 {formatRelativeTime(dev.last_library_pull_at)} · 上传 {formatRelativeTime(dev.last_library_push_at)}
                                </div>
                                {dev.written_records_count > 0 && (
                                  <div className="muted-sm" style={{ fontSize: 11.5 }}>
                                    贡献 {dev.written_records_count} 条（{dev.written_media_count} 作品）
                                  </div>
                                )}
                              </div>
                            )}
                          </td>
                          <td>
                            {dev.device_class === 'web' ? (
                              <span className="muted-sm">-</span>
                            ) : (
                              <div style={{ fontSize: 12 }}>
                                <div>
                                  Seq <strong>#{dev.last_change_seq}</strong> / #{dev.latest_change_seq}
                                </div>
                                <div className="muted-sm" style={{ fontSize: 11.5 }}>
                                  {dev.last_state_sync_at ? `${formatRelativeTime(dev.last_state_sync_at)} (${formatDateTime(dev.last_state_sync_at)})` : '未同步'}
                                </div>
                              </div>
                            )}
                          </td>
                          <td>
                            <div style={{ fontSize: 12 }}>
                              <div>{formatRelativeTime(dev.last_seen_at || dev.created_at)}</div>
                              <div className="muted-sm" style={{ fontSize: 11.5 }}>
                                活跃会话 {dev.active_sessions}
                                {dev.last_ip ? ` · ${dev.last_ip}` : ''}
                              </div>
                            </div>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )}
            </div>

            {/* Recent Activity Feed */}
            <div className="card-box">
              <div className="card-title-row">
                <h3 className="card-title">
                  <Clock size={16} style={{ color: 'var(--accent)' }} />
                  最近同步动态
                </h3>
                <span className="tag">最近 {activities.length} 条</span>
              </div>

              {activities.length === 0 ? (
                <div className="empty-state" style={{ padding: '24px 12px' }}>
                  <Activity size={28} style={{ opacity: 0.45 }} />
                  <div style={{ fontSize: 13 }}>暂无同步动态记录</div>
                  <div className="muted-sm">当任意客户端上传媒体索引、播放进度、收藏或片单后会在此实时显示</div>
                </div>
              ) : (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                  {activities.map((item, idx) => (
                    <div
                      key={`${item.category}-${item.kind}-${item.op}-${item.timestamp}-${idx}`}
                      className="setting-row"
                      style={{ padding: '10px 14px' }}
                    >
                      <div className="setting-row-text">
                        <div className="flex-row" style={{ gap: 8, flexWrap: 'wrap' }}>
                          <span className={`tag ${item.category === 'library' ? 'accent' : ''}`}>
                            {item.category === 'library' ? '媒体库' : '个人状态'}
                          </span>
                          <span className="setting-row-title" style={{ fontSize: 13 }}>
                            {describeActivity(item)}
                          </span>
                          {item.max_revision ? (
                            <span className="muted-sm" style={{ fontFamily: 'var(--font-mono)', fontSize: 11.5 }}>
                              Rev #{item.max_revision}
                            </span>
                          ) : null}
                          {item.max_seq ? (
                            <span className="muted-sm" style={{ fontFamily: 'var(--font-mono)', fontSize: 11.5 }}>
                              Seq #{item.max_seq}
                            </span>
                          ) : null}
                        </div>
                        <span className="setting-row-desc">
                          {item.device_name ? `来源设备：${item.device_name}` : '来源设备：已同步客户端'}
                          {item.bytes ? ` · 密文 ${formatBytes(item.bytes)}` : ''}
                        </span>
                      </div>
                      <div style={{ textAlign: 'right', flexShrink: 0 }}>
                        <div style={{ fontSize: 12.5, fontWeight: 600 }}>{formatRelativeTime(item.timestamp)}</div>
                        <div className="muted-sm" style={{ fontSize: 11.5 }}>{formatDateTime(item.timestamp)}</div>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </>
        )
      )}
    </div>
  );
};
