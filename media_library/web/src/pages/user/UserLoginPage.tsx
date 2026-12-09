import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { AlertCircle, Loader2, LogIn, ShieldCheck } from 'lucide-react';
import { ApiError } from '../../api/client';
import { setUserToken, userApi } from '../../api/userClient';
import { useApp } from '../../contexts/AppContext';
import { useUser } from '../../contexts/UserContext';
import { BrandLogo } from '../../components/BrandLogo';
import { WebQrLogin } from './WebQrLogin';

function formatUserAuthError(err: unknown): string {
  if (err instanceof ApiError) {
    if (err.status === 401 || err.errorCode === 'invalid_credentials') {
      return '用户名或密码错误';
    }
    if (err.status === 403 || err.errorCode === 'forbidden') {
      return '该账号当前被禁用，请联系管理员';
    }
    if (err.status === 429 || err.errorCode === 'rate_limited') {
      return '尝试过于频繁，请稍后再试';
    }
    return err.message || `请求失败 (${err.status})`;
  }
  if (err instanceof Error && err.message) {
    return err.message;
  }
  return '登录失败，请检查网络连接';
}

export const UserLoginPage: React.FC = () => {
  const { bootstrap, toast } = useApp();
  const { refreshUserAuth } = useUser();

  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [method, setMethod] = useState(() =>
    window.matchMedia('(max-width: 600px)').matches ? 'password' : 'qr',
  );
  const [errorMsg, setErrorMsg] = useState('');

  const serverTitle = bootstrap?.server_name || 'DSPLAY Media Library';

  const completeLogin = async (accessToken?: string) => {
    if (!accessToken) {
      throw new Error('服务端未返回访问令牌');
    }
    setUserToken(accessToken);
    toast('登录成功', 'success');
    await refreshUserAuth();
  };

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setErrorMsg('');
    try {
      const res = await userApi.login(username.trim(), password);
      await completeLogin(res.access_token);
    } catch (err) {
      const msg = formatUserAuthError(err);
      setErrorMsg(msg);
      toast(msg, 'error');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="auth-screen">
      <div className="glass-panel auth-card">
        <div className="flex-row" style={{ gap: 12 }}>
          <BrandLogo size={44} alt={serverTitle} />
          <div>
            <h2 style={{ margin: 0, fontSize: 22 }}>登录用户中心</h2>
            <div className="muted-sm">{serverTitle}</div>
          </div>
        </div>

        <div className="setting-row" style={{ padding: '10px 12px' }}>
          <div className="flex-row" style={{ gap: 8, flexWrap: 'nowrap' }}>
            <ShieldCheck
              size={16}
              style={{ color: 'var(--accent)', flexShrink: 0 }}
            />
            <span className="muted-sm" style={{ lineHeight: 1.45 }}>
              使用 DSPLAY 客户端账号登录，查看已登录设备及账号安全设置。
            </span>
          </div>
        </div>

        <div className="user-login-method">
          {[
            ['qr', '扫码登录'],
            ['password', '密码登录'],
          ].map(([id, label]) => (
            <button
              type="button"
              key={id}
              disabled={busy}
              aria-pressed={method === id}
              onClick={() => {
                setMethod(id);
                setErrorMsg('');
              }}
            >
              {label}
            </button>
          ))}
        </div>
        {method === 'qr' ? (
          <WebQrLogin onLogin={completeLogin} />
        ) : (
          <form className="user-password-form" onSubmit={handleLogin}>
            <div className="field">
              <label>用户名 / 邮箱</label>
              <input
                className="input"
                required
                autoFocus
                placeholder="请输入用户名"
                value={username}
                onChange={(e) => {
                  setUsername(e.target.value);
                  if (errorMsg) setErrorMsg('');
                }}
              />
            </div>

            <div className="field">
              <label>密码</label>
              <input
                className="input"
                type="password"
                required
                placeholder="请输入登录密码"
                value={password}
                onChange={(e) => {
                  setPassword(e.target.value);
                  if (errorMsg) setErrorMsg('');
                }}
              />
            </div>

            {errorMsg && (
              <div
                role="alert"
                className="flex-row"
                style={{
                  gap: 8,
                  padding: '10px 12px',
                  borderRadius: 10,
                  background: 'rgba(239, 68, 68, 0.12)',
                  border: '1px solid rgba(239, 68, 68, 0.35)',
                  color: 'var(--danger)',
                  fontSize: 13,
                }}
              >
                <AlertCircle size={15} style={{ flexShrink: 0 }} />
                <span>{errorMsg}</span>
              </div>
            )}

            <button type="submit" className="btn btn-primary" disabled={busy}>
              {busy ? (
                <Loader2 size={16} className="spin" />
              ) : (
                <LogIn size={16} />
              )}
              {busy ? '正在登录...' : '登录用户面板'}
            </button>
          </form>
        )}

        <div
          className="flex-row"
          style={{ justifyContent: 'center', paddingTop: 4 }}
        >
          <Link
            to="/admin"
            className="muted-sm"
            style={{ textDecoration: 'underline', textUnderlineOffset: 3 }}
          >
            平台管理员入口 →
          </Link>
        </div>
      </div>
    </div>
  );
};
