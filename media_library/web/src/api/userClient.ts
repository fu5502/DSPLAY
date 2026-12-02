import { ApiError } from './client';
import type {
  AccountOverview,
  DeviceView,
  SessionView,
  UserAuthResult,
  UserPrincipal,
} from '../types';

const USER_TOKEN_STORAGE_KEY = 'media_library_user_token';
const WEB_DEVICE_ID_KEY = 'media_library_web_device_id';

export function getUserToken(): string {
  return localStorage.getItem(USER_TOKEN_STORAGE_KEY) || '';
}

export function setUserToken(tok: string): void {
  if (tok) {
    localStorage.setItem(USER_TOKEN_STORAGE_KEY, tok);
  } else {
    localStorage.removeItem(USER_TOKEN_STORAGE_KEY);
  }
}

export function getOrCreateWebDeviceId(): string {
  const existing = localStorage.getItem(WEB_DEVICE_ID_KEY);
  if (existing) return existing;
  const generated =
    typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
      ? `web-${crypto.randomUUID()}`
      : `web-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
  localStorage.setItem(WEB_DEVICE_ID_KEY, generated);
  return generated;
}

function detectPlatformAndName(): { platform: string; name: string } {
  const ua = typeof navigator !== 'undefined' ? navigator.userAgent : '';
  let platform = 'Web';
  if (/Windows/i.test(ua)) platform = 'Windows';
  else if (/Macintosh|Mac OS X/i.test(ua)) platform = 'macOS';
  else if (/Android/i.test(ua)) platform = 'Android';
  else if (/iPhone|iPad|iPod/i.test(ua)) platform = 'iOS';
  else if (/Linux/i.test(ua)) platform = 'Linux';

  let browser = 'Browser';
  if (/Edg\//i.test(ua)) browser = 'Edge';
  else if (/Chrome\//i.test(ua)) browser = 'Chrome';
  else if (/Firefox\//i.test(ua)) browser = 'Firefox';
  else if (/Safari\//i.test(ua)) browser = 'Safari';

  return {
    platform,
    name: `${platform} ${browser} 用户面板`,
  };
}

export function getWebDeviceInput() {
  const { platform, name } = detectPlatformAndName();
  return {
    device_id: getOrCreateWebDeviceId(),
    class: 'web',
    platform,
    name,
    app_version: 'web-1.0',
  };
}

export async function userRequest<T>(path: string, opts: RequestInit = {}): Promise<T> {
  const token = getUserToken();
  const headers: Record<string, string> = {
    Accept: 'application/json',
    ...(opts.headers as Record<string, string> | undefined),
  };
  if (opts.body && !headers['Content-Type']) {
    headers['Content-Type'] = 'application/json';
  }
  if (token) {
    headers['Authorization'] = `Bearer ${token}`;
  }
  const resp = await fetch(path, { ...opts, headers });
  const text = await resp.text();
  let json: Record<string, unknown> = {};
  try {
    json = text ? (JSON.parse(text) as Record<string, unknown>) : {};
  } catch {
    json = { message: text || `HTTP ${resp.status}` };
  }
  if (!resp.ok) {
    const code = typeof json.error === 'string' ? json.error : `http_${resp.status}`;
    const msg = typeof json.message === 'string' && json.message ? json.message : `请求失败 (${resp.status})`;
    throw new ApiError(resp.status, code, msg);
  }
  return json as T;
}

export const userApi = {
  login: (username: string, password: string) =>
    userRequest<UserAuthResult>('/api/v1/auth/login', {
      method: 'POST',
      body: JSON.stringify({
        username,
        password,
        device: getWebDeviceInput(),
      }),
    }),

  logout: () => userRequest<{ code: number }>('/api/v1/auth/logout', { method: 'POST' }),

  me: () =>
    userRequest<{
      code: number;
      principal: UserPrincipal;
    }>('/api/v1/auth/me'),

  changePassword: (old_password: string, new_password: string) =>
    userRequest<{ code: number }>('/api/v1/auth/change-password', {
      method: 'POST',
      body: JSON.stringify({ old_password, new_password }),
    }),

  listDevices: () =>
    userRequest<{ code: number; devices: DeviceView[] }>('/api/v1/account/devices'),

  overview: () =>
    userRequest<{ code: number; overview: AccountOverview }>('/api/v1/account/overview'),

  revokeDevice: (id: string) =>
    userRequest<{ code: number }>(`/api/v1/account/devices/${encodeURIComponent(id)}`, {
      method: 'DELETE',
    }),

  listSessions: () =>
    userRequest<{ code: number; sessions: SessionView[] }>('/api/v1/account/sessions'),

  revokeSession: (tokenId: string) =>
    userRequest<{ code: number }>(`/api/v1/account/sessions/${encodeURIComponent(tokenId)}`, {
      method: 'DELETE',
    }),

};
