import { Link } from 'react-router-dom';
import { useUser } from '../../contexts/UserContext';

export function UserOverviewPage() {
  const { principal } = useUser();
  return <main className="page">
    <h1 className="page-title">{principal?.nickname || '我的账号'}</h1>
    <p className="page-subtitle">账号 ID {principal?.account_id}</p>
    <nav className="glass-panel" style={{padding: 20, display: 'flex', gap: 20}}>
      <Link to="/app/devices">设备与会话</Link>
      <Link to="/app/security">账号与安全</Link>
    </nav>
  </main>;
}
