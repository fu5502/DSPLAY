import React, { useState } from 'react';
import { NavLink, useLocation } from 'react-router-dom';
import {
  Activity,
  Bug,
  Database,
  LogOut,
  MonitorSmartphone,
  PanelLeftClose,
  PanelLeftOpen,
  ScrollText,
  Settings,
  Shield,
  ShieldCheck,
  Ticket,
  Users,
} from 'lucide-react';
import { useApp } from '../contexts/AppContext';
import { BrandLogo } from './BrandLogo';

const ROUTE_TITLES: Record<string, { title: string; subtitle: string }> = {
  '/admin': { title: '平台概览', subtitle: '账号、同步服务与公共元数据缓存' },
  '/admin/accounts': { title: '用户账号管理', subtitle: '账号生命周期、配额调控与强制登出' },
  '/admin/invites': { title: '注册策略与邀请码', subtitle: '控制自助注册模式与邀请码发放' },
  '/admin/settings': { title: '刮削与平台设置', subtitle: 'TMDB、多数据源连通、识别词库与站点外观' },
  '/admin/metadata': { title: '公共元数据缓存', subtitle: '跨用户共享的影视条目、季集与海报缓存管理' },
  '/admin/logs': { title: '系统运行日志', subtitle: '实时日志流与服务端日志文件导出' },
  '/admin/client-logs': { title: '客户端上报日志', subtitle: '按设备与日期筛选查看客户端诊断日志' },
  '/admin/crashes': { title: '客户端崩溃监控', subtitle: '自托管 Sentry Envelope 接收与 DWARF 堆栈还原中心' },
  '/admin/audit': { title: '审计日志与安全', subtitle: '平台管理凭据变更与敏感操作追踪' },
};

export const AppShell: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const { bootstrap, admin, logout } = useApp();
  const location = useLocation();
  const [collapsed, setCollapsed] = useState(false);
  const serverTitle = bootstrap?.server_name || 'DSplay Media';
  const routeMeta = ROUTE_TITLES[location.pathname] || ROUTE_TITLES['/admin'];

  return (
    <div className="app-shell">
      <aside className={`sidebar ${collapsed ? 'collapsed' : ''}`}>
        <div className="brand-row">
          <NavLink to="/admin" className="brand-logo" title={serverTitle}>
            <BrandLogo size={32} alt={serverTitle} />
            <span className="brand-title">{serverTitle}</span>
          </NavLink>
          <button
            type="button"
            className="btn btn-icon"
            style={{ width: 30, height: 30, padding: 0 }}
            onClick={() => setCollapsed((v) => !v)}
            title={collapsed ? '展开侧边栏' : '收起侧边栏'}
          >
            {collapsed ? <PanelLeftOpen size={15} /> : <PanelLeftClose size={15} />}
          </button>
        </div>

        <div className="sidebar-scroll">
          <div>
            <div className="nav-group-label">平台运营</div>
            <nav className="nav-list">
              <NavLink to="/admin" end className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="平台概览">
                <Activity size={18} />
                <span className="nav-text">平台概览</span>
              </NavLink>
              <NavLink to="/admin/accounts" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="用户账号管理">
                <Users size={18} />
                <span className="nav-text">用户账号管理</span>
              </NavLink>
              <NavLink to="/admin/invites" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="注册与邀请码">
                <Ticket size={18} />
                <span className="nav-text">注册与邀请码</span>
              </NavLink>
            </nav>
          </div>

          <div>
            <div className="nav-group-label">刮削与系统</div>
            <nav className="nav-list">
              <NavLink to="/admin/settings" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="刮削与平台设置">
                <Settings size={18} />
                <span className="nav-text">刮削与平台设置</span>
              </NavLink>
              <NavLink to="/admin/metadata" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="公共元数据缓存">
                <Database size={18} />
                <span className="nav-text">公共元数据缓存</span>
              </NavLink>
              <NavLink to="/admin/logs" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="系统运行日志">
                <ScrollText size={18} />
                <span className="nav-text">系统运行日志</span>
              </NavLink>
              <NavLink to="/admin/client-logs" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="客户端上报日志">
                <MonitorSmartphone size={18} />
                <span className="nav-text">客户端上报日志</span>
              </NavLink>
              <NavLink to="/admin/crashes" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="崩溃监控">
                <Bug size={18} />
                <span className="nav-text">崩溃监控</span>
              </NavLink>
              <NavLink to="/admin/audit" className={({ isActive }) => `nav-item ${isActive ? 'active' : ''}`} title="审计日志与安全">
                <Shield size={18} />
                <span className="nav-text">审计日志与安全</span>
              </NavLink>
            </nav>
          </div>
        </div>

        <div className="sidebar-footer">
          <div className="flex-row sidebar-user-meta" style={{ gap: 10, minWidth: 0, flexWrap: 'nowrap' }}>
            <span className="avatar-circle" style={{ width: 30, height: 30, fontSize: 12 }}>
              {(admin?.username || 'A').slice(0, 1)}
            </span>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontSize: 13, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                {admin?.username || 'admin'}
              </div>
              <div className="muted-sm" style={{ fontSize: 11 }}>
                平台管理员{bootstrap?.version ? ` · v${bootstrap.version}` : ''}
              </div>
            </div>
          </div>
          <button
            type="button"
            className="btn btn-icon"
            style={{ width: 32, height: 32, padding: 0 }}
            title="退出管理后台"
            onClick={() => void logout()}
          >
            <LogOut size={15} />
          </button>
        </div>
      </aside>

      <div className="main-area">
        <header className="topbar">
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, minWidth: 0 }}>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontSize: 15, fontWeight: 700, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {routeMeta.title}
              </div>
              <div className="muted-sm" style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {routeMeta.subtitle}
              </div>
            </div>
          </div>

          <div className="topbar-right">
            <span className="privacy-pill" title="平台管理员不访问任何用户文件名、路径、媒体源或观看历史">
              <ShieldCheck size={13} />
              <span>零隐私运维</span>
            </span>


          </div>
        </header>

        <main className="page-content">{children}</main>
      </div>

      <nav className="mobile-dock">
        <NavLink to="/admin" end className={({ isActive }) => `mobile-dock-item ${isActive ? 'active' : ''}`}>
          <Activity size={18} />
          <span>概览</span>
        </NavLink>
        <NavLink to="/admin/accounts" className={({ isActive }) => `mobile-dock-item ${isActive ? 'active' : ''}`}>
          <Users size={18} />
          <span>账号</span>
        </NavLink>
        <NavLink to="/admin/invites" className={({ isActive }) => `mobile-dock-item ${isActive ? 'active' : ''}`}>
          <Ticket size={18} />
          <span>邀请</span>
        </NavLink>
        <NavLink to="/admin/settings" className={({ isActive }) => `mobile-dock-item ${isActive ? 'active' : ''}`}>
          <Settings size={18} />
          <span>设置</span>
        </NavLink>
        <NavLink to="/admin/logs" className={({ isActive }) => `mobile-dock-item ${isActive ? 'active' : ''}`}>
          <ScrollText size={18} />
          <span>日志</span>
        </NavLink>
      </nav>
    </div>
  );
};
