import React, { useState } from 'react';
import { Info, KeyRound, Loader2 } from 'lucide-react';
import { userApi } from '../../api/userClient';
import { useApp } from '../../contexts/AppContext';

export const UserSecurityPage: React.FC = () => {
  const { toast } = useApp();
  const [oldPassword, setOldPassword] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [pwBusy, setPwBusy] = useState(false);

  const handleChangePassword = async (e: React.FormEvent) => {
    e.preventDefault();
    if (pwBusy) return;
    if (newPassword !== confirmPassword) {
      toast('两次输入的新密码不一致', 'error');
      return;
    }
    setPwBusy(true);
    try {
      await userApi.changePassword(oldPassword, newPassword);
      setOldPassword('');
      setNewPassword('');
      setConfirmPassword('');
      toast('登录密码已更新', 'success');
    } catch (err) {
      toast((err as Error).message, 'error');
    } finally {
      setPwBusy(false);
    }
  };

  return (
    <div className="page">
      {/* Password Change */}
      <div className="glass-panel" style={{ padding: 20 }}>
        <div className="card-title-row">
          <h2 className="card-title">
            <KeyRound size={16} style={{ color: 'var(--warning)' }} />
            修改账号密码
          </h2>
        </div>

          <form onSubmit={handleChangePassword} style={{ display: 'flex', flexDirection: 'column', gap: 14, maxWidth: 480 }}>
            <div className="setting-row" style={{ borderColor: 'rgba(124, 196, 255, 0.25)' }}>
              <div className="flex-row" style={{ gap: 8, flexWrap: 'nowrap' }}>
                <Info size={16} style={{ color: 'var(--accent)', flexShrink: 0 }} />
                <span className="muted-sm" style={{ lineHeight: 1.5 }}>
                  若你已在 TTPlay 客户端开启端到端加密（E2EE）密钥包装，建议通过客户端修改密码，以便同步重封装账号密钥。
                </span>
              </div>
            </div>

            <div className="field">
              <label>当前密码</label>
              <input
                className="input"
                type="password"
                required
                value={oldPassword}
                onChange={(e) => setOldPassword(e.target.value)}
              />
            </div>
            <div className="field">
              <label>新密码（至少 8 位）</label>
              <input
                className="input"
                type="password"
                required
                minLength={8}
                value={newPassword}
                onChange={(e) => setNewPassword(e.target.value)}
              />
            </div>
            <div className="field">
              <label>确认新密码</label>
              <input
                className="input"
                type="password"
                required
                minLength={8}
                value={confirmPassword}
                onChange={(e) => setConfirmPassword(e.target.value)}
              />
            </div>
            <div className="flex-row">
              <button type="submit" className="btn btn-primary" disabled={pwBusy}>
                {pwBusy ? <Loader2 size={15} className="spin" /> : <KeyRound size={15} />}
                更新登录密码
              </button>
            </div>
          </form>
      </div>
    </div>
  );
};
