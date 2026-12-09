import { useEffect, useRef, useState } from 'react';
import QRCode from 'qrcode';
import { getWebDeviceInput, userRequest } from '../../api/userClient';

type Ticket = { qr_id: string; poll_secret: string; expires_at: number };
type Poll = { status: string; access_token?: string };

export function WebQrLogin({
  onLogin,
}: {
  onLogin: (token: string) => Promise<void>;
}) {
  const complete = useRef(onLogin);
  complete.current = onLogin;
  const [attempt, setAttempt] = useState(0);
  const [image, setImage] = useState('');
  const [message, setMessage] = useState('');
  const [stage, setStage] = useState('loading');
  const [remaining, setRemaining] = useState(0);

  useEffect(() => {
    let active = true;
    let ticket: Ticket | undefined;
    let consumed = false;
    let timer: ReturnType<typeof setTimeout>;
    const post = <T,>(path: string, body: unknown) =>
      userRequest<T>('/api/v1/auth/qr' + path, {
        method: 'POST',
        body: JSON.stringify(body),
      });
    const cancel = () => {
      if (ticket && !consumed) {
        void fetch('/api/v1/auth/qr/' + ticket.qr_id + '/cancel', {
          method: 'POST',
          keepalive: true,
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ poll_secret: ticket.poll_secret }),
        }).catch(() => {});
      }
    };
    const stop = () => {
      active = false;
      clearTimeout(timer);
      cancel();
    };
    const fail = (reason: unknown) => {
      if (!active) return;
      setMessage(reason instanceof Error ? reason.message : '二维码加载失败');
      setStage('retry');
      cancel();
    };
    const poll = async () => {
      if (!active || !ticket) return;
      try {
        const seconds = Math.max(
          0,
          Math.ceil((ticket.expires_at - Date.now()) / 1000),
        );
        setRemaining(seconds);
        if (!seconds) throw new Error('二维码已过期');
        const res = await post<Poll>('/' + ticket.qr_id + '/poll?progress=1', {
          poll_secret: ticket.poll_secret,
        });
        if (res.status === 'confirmed' && res.access_token) {
          consumed = true;
          if (active) await complete.current(res.access_token);
          else
            await fetch('/api/v1/auth/logout', {
              method: 'POST',
              headers: { Authorization: 'Bearer ' + res.access_token },
            });
          return;
        }
        if (!active) return;
        if (!['pending', 'scanned'].includes(res.status))
          throw new Error(
            res.status === 'cancelled' ? '已取消授权' : '二维码已过期',
          );
        setStage(res.status);
        timer = setTimeout(() => void poll(), 1500);
      } catch (error) {
        fail(error);
      }
    };
    const start = async () => {
      setStage('loading');
      setImage('');
      setMessage('');
      // Web only receives a user-center session. It never needs the native library key.
      const challenge = btoa(
        String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32))),
      );
      const device = getWebDeviceInput();
      ticket = await post<Ticket>('', {
        device_class: 'web',
        platform: device.platform,
        device_name: device.name,
        ephemeral_pubkey: challenge,
      });
      if (!active) {
        cancel();
        return;
      }
      const fragment = challenge.replace(/\+/g, '-').replace(/\//g, '_');
      const png = await QRCode.toDataURL(
        'dsplay://account-login/' + ticket.qr_id + '#' + fragment,
        { width: 300, margin: 4 },
      );
      if (!active) return;
      setImage(png);
      await poll();
    };
    void start().catch(fail);
    window.addEventListener('pagehide', stop);
    const restore = (event: PageTransitionEvent) => {
      if (event.persisted) setAttempt((n) => n + 1);
    };
    window.addEventListener('pageshow', restore);
    return () => {
      window.removeEventListener('pagehide', stop);
      window.removeEventListener('pageshow', restore);
      stop();
    };
  }, [attempt]);
  return (
    <div className="user-qr">
      <div className="user-qr-code">
        {stage === 'pending' && image ? (
          <img src={image} alt="DSPLAY 网页用户中心登录二维码" />
        ) : (
          <div aria-live="polite">
            {stage === 'retry' ? (
              <>
                {message}
                <button
                  type="button"
                  className="btn"
                  onClick={() => setAttempt((n) => n + 1)}
                >
                  刷新二维码
                </button>
              </>
            ) : stage === 'scanned' ? (
              '已扫码，请在手机上确认登录'
            ) : (
              '正在生成二维码…'
            )}
          </div>
        )}
      </div>
      {stage === 'pending' && (
        <small>
          二维码有效期 {Math.floor(remaining / 60)}:
          {String(remaining % 60).padStart(2, '0')}
        </small>
      )}
      <p>
        打开手机 DSPLAY，点媒体库右上角头像
        <br />
        选择「扫一扫登录」
      </p>
    </div>
  );
}
