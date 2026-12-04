import { useEffect, useState } from 'react';
import { api, type DriveAppSettingsRecord } from '../api/client';

const names: Record<string, string> = {
  'quark-fn': '夸克 · 飞牛 FN', '115': '115 网盘', '123': '123 云盘',
  'onedrive-personal': 'OneDrive（个人）', aliyun: '阿里云盘', baidu: '百度网盘',
};
const empty = { client_id: '', origin: '', fn_app: '', secret_set: false };

export function DriveAppSettings() {
  const [saved, setSaved] = useState<Record<string, DriveAppSettingsRecord>>({});
  const [provider, setProvider] = useState('quark-fn');
  const [form, setForm] = useState(empty);
  const [secret, setSecret] = useState('');
  const [busy, setBusy] = useState(true);
  const [message, setMessage] = useState('');
  useEffect(() => {
    let active = true;
    api.driveApps().then(r => { if (active) setSaved(r.providers); })
      .catch(e => { if (active) setMessage(String(e)); })
      .finally(() => { if (active) setBusy(false); });
    return () => { active = false; };
  }, []);
  useEffect(() => {
    const record = saved[provider] ?? empty;
    setForm({ ...record, origin: record.origin || window.location.origin, fn_app: record.fn_app || (provider === 'quark-fn' ? 'com.trim.cloudstorage' : '') });
    setSecret('');
  }, [provider, saved]);

  async function save() {
    setBusy(true); setMessage('');
    try {
      await api.saveDriveApp(provider, { client_id: form.client_id.trim(), origin: form.origin.trim(), fn_app: form.fn_app.trim(), secret });
      setSaved(prev => ({ ...prev, [provider]: { ...form, secret_set: (provider !== 'quark-fn' || Boolean(form.client_id)) && (Boolean(secret) || form.secret_set) } }));
      setMessage('网盘应用配置已保存');
    } catch (e) { setMessage(String(e)); }
    finally { setBusy(false); }
  }
  return <section className="card-box page-stack">
    <h3 className="card-title">网盘 OAuth 应用</h3>
    <fieldset disabled={busy} style={{ border: 0, padding: 0, margin: 0 }} className="grid-2">
      <div className="field"><label htmlFor="drive-provider">网盘</label>
        <select id="drive-provider" className="input" value={provider} onChange={e => { setProvider(e.target.value); setMessage(''); }}>
          {Object.entries(names).map(([id,name]) => <option key={id} value={id}>{name}</option>)}
        </select></div>
      <div className="field"><label htmlFor="drive-origin">TTPlay 公网 HTTPS 地址</label>
        <input id="drive-origin" className="input" value={form.origin} onChange={e => setForm({...form, origin:e.target.value})}/></div>
      <div className="field"><label htmlFor="drive-id">{provider === 'baidu' ? '百度 API Key' : provider === 'quark-fn' ? '夸克 AppID（可选覆盖）' : '应用 Client ID / AppID'}</label>
        <input id="drive-id" className="input" value={form.client_id} onChange={e => setForm({...form, client_id:e.target.value})}/></div>
      <div className="field"><label htmlFor="drive-key">{provider === 'quark-fn' ? '夸克 SignKey（与 AppID 成对填写）' : provider === 'baidu' ? '百度 Secret Key' : 'Client Secret'}</label>
        <input id="drive-key" className="input" type="password" autoComplete="new-password" value={secret}
          placeholder={form.secret_set ? '已配置，留空保留' : '填写应用密钥'} onChange={e => setSecret(e.target.value)}/></div>
      {provider === 'quark-fn' && <div className="field"><label htmlFor="drive-fn">飞牛 OAuth 网关应用标识 trimAppId</label>
        <input id="drive-fn" className="input" value={form.fn_app} onChange={e => setForm({...form, fn_app:e.target.value})}/></div>}
    </fieldset>
    <div className="field"><label>在开放平台登记的回调地址</label>
      <code>{form.origin.trim().replace(/\/+$/, '')}/api/v1/drive/oauth/{provider}/callback</code></div>
    <div><button type="button" className="btn btn-primary" disabled={busy} onClick={() => void save()}>保存网盘配置</button></div>
    {message && <div role="status">{message}</div>}
  </section>;
}
