import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;

import '../http_range_reader.dart';
import '../storage_driver.dart';
import 'oauth_drive_grant.dart';
import 'pan189_api.dart' show DirectDriveItem, DirectDrivePage;

const String guangyapanWebLoginUrl = 'https://www.guangyapan.com/';
const String guangyapanAccountBaseUrl = 'https://account.guangyapan.com';
const String guangyapanApiBaseUrl = 'https://api.guangyapan.com';
const String guangyapanDefaultClientId = 'aMe-8VSlkrbQXpUR';
const String guangyapanRootFolderId = '';

const int _guangyapanPageSize = 100;
const Duration _guangyapanTimeout = Duration(seconds: 20);

/// Normalizes a 32-character hex device ID; returns empty string if invalid.
String guangyapanNormalizeDeviceId(String raw) {
  final cleaned = raw.trim().toLowerCase().replaceAll('-', '');
  if (RegExp(r'^[0-9a-f]{32}$').hasMatch(cleaned)) {
    return cleaned;
  }
  return '';
}

/// Generates a random 32-character lowercase hex device identifier.
String guangyapanGenerateDeviceId({Random? random}) {
  final rng = random ?? Random();
  final sb = StringBuffer();
  for (var i = 0; i < 32; i++) {
    sb.write(rng.nextInt(16).toRadixString(16));
  }
  return sb.toString();
}

/// Builds request headers expected by `account.guangyapan.com`.
Map<String, String> guangyapanAccountHeaders({
  required String clientId,
  required String deviceId,
  String deviceSign = '',
  String? accessToken,
}) {
  final effectiveClientId = clientId.trim().isNotEmpty ? clientId.trim() : guangyapanDefaultClientId;
  final effectiveDeviceId = guangyapanNormalizeDeviceId(deviceId);
  final resolvedDeviceId = effectiveDeviceId.isNotEmpty ? effectiveDeviceId : guangyapanGenerateDeviceId();
  final resolvedSign = deviceSign.trim().isNotEmpty ? deviceSign.trim() : 'wdi10.$resolvedDeviceId';
  return {
    'Accept': 'application/json, text/plain, */*',
    'Content-Type': 'application/json',
    'X-Device-Model': 'chrome%2F147.0.0.0',
    'X-Device-Name': 'PC-Chrome',
    'X-Device-Sign': resolvedSign,
    'X-Net-Work-Type': 'NONE',
    'X-OS-Version': 'MacIntel',
    'X-Platform-Version': '1',
    'X-Protocol-Version': '301',
    'X-Provider-Name': 'NONE',
    'X-SDK-Version': '9.0.2',
    'X-Client-Id': effectiveClientId,
    'X-Client-Version': '0.0.1',
    'X-Device-Id': resolvedDeviceId,
    if (accessToken != null && accessToken.isNotEmpty) 'Authorization': 'Bearer $accessToken',
  };
}

/// Builds request headers expected by `api.guangyapan.com`.
Map<String, String> guangyapanApiHeaders({required String accessToken, required String deviceId}) {
  final effectiveDeviceId = guangyapanNormalizeDeviceId(deviceId);
  final resolvedDeviceId = effectiveDeviceId.isNotEmpty ? effectiveDeviceId : guangyapanGenerateDeviceId();
  return {
    'Accept': 'application/json, text/plain, */*',
    'Content-Type': 'application/json',
    'Did': resolvedDeviceId,
    'Dt': '4',
    'Authorization': 'Bearer $accessToken',
  };
}

/// JS capture script injected into WebView for 光鸭云盘 login.
String buildGuangyapanCaptureScript({required bool isDesktop}) {
  final postExpr = isDesktop
      ? "if (window.desktopWebview && typeof window.desktopWebview.postMessage === 'function') { window.desktopWebview.postMessage('direct_auth_captured', serialized); }"
      : "if (window.DSplayDirectAuth && typeof window.DSplayDirectAuth.postMessage === 'function') { window.DSplayDirectAuth.postMessage(serialized); }";

  return '''
(() => {
  if (window.__dsplayGuangyaHooked) return;
  window.__dsplayGuangyaHooked = true;

  const state = {
    access_token: '',
    refresh_token: '',
    client_id: '',
    device_id: '',
    device_sign: '',
    expires_in: 0,
    expires_at: 0,
    sub: ''
  };
  let reported = false;
  let partialTimer = null;

  const emitNow = () => {
    if (reported || !state.access_token) return;
    reported = true;
    if (partialTimer) {
      clearTimeout(partialTimer);
      partialTimer = null;
    }
    try {
      const serialized = JSON.stringify(state);
      $postExpr
    } catch (_) {}
  };

  const considerEmit = () => {
    if (reported || !state.access_token) return;
    if (state.refresh_token) {
      emitNow();
      return;
    }
    if (!partialTimer) {
      partialTimer = setTimeout(() => {
        scanLocalStorage();
        emitNow();
      }, 1500);
    }
  };

  const absorbTokenPayload = (obj) => {
    if (!obj || typeof obj !== 'object') return;
    const at = typeof obj.access_token === 'string' ? obj.access_token.trim() : '';
    const rt = typeof obj.refresh_token === 'string' ? obj.refresh_token.trim() : '';
    if (at) state.access_token = at;
    if (rt) state.refresh_token = rt;
    if (typeof obj.sub === 'string' && obj.sub.trim()) state.sub = obj.sub.trim();
    if (typeof obj.expires_in === 'number' && obj.expires_in > 0) state.expires_in = obj.expires_in;
    if (obj.expires_at) {
      const parsed = typeof obj.expires_at === 'number'
        ? obj.expires_at
        : Math.floor(Date.parse(obj.expires_at) / 1000);
      if (Number.isFinite(parsed) && parsed > 0) state.expires_at = parsed;
    }
  };

  const absorbHeaders = (name, value) => {
    if (!name || typeof value !== 'string') return;
    const lower = String(name).toLowerCase();
    const val = value.trim();
    if (!val) return;
    if (lower === 'x-client-id') state.client_id = val;
    if (lower === 'x-device-id' || lower === 'did') state.device_id = val;
    if (lower === 'x-device-sign') state.device_sign = val;
    if (lower === 'authorization' && val.toLowerCase().startsWith('bearer ')) {
      const token = val.slice(7).trim();
      if (token) state.access_token = token;
    }
  };

  const scanLocalStorage = () => {
    try {
      const devId = localStorage.getItem('swangpan_web_device_id');
      if (devId && devId.trim()) state.device_id = devId.trim();
      for (let i = 0; i < localStorage.length; i++) {
        const key = localStorage.key(i) || '';
        if (!key.startsWith('credentials_')) continue;
        const suffix = key.slice('credentials_'.length);
        const atIdx = suffix.indexOf('@');
        const cid = atIdx >= 0 ? suffix.slice(0, atIdx) : suffix;
        if (cid && !state.client_id) state.client_id = cid;
        const raw = localStorage.getItem(key);
        if (!raw) continue;
        try {
          const parsed = JSON.parse(raw);
          absorbTokenPayload(parsed);
        } catch (_) {}
      }
      considerEmit();
    } catch (_) {}
  };

  const origFetch = window.fetch;
  if (typeof origFetch === 'function') {
    window.fetch = async function(input, init) {
      const url = typeof input === 'string' ? input : (input && input.url) || '';
      const hdrs = init && init.headers;
      if (hdrs) {
        if (typeof hdrs.forEach === 'function') {
          hdrs.forEach((v, k) => absorbHeaders(k, v));
        } else if (Array.isArray(hdrs)) {
          for (const pair of hdrs) {
            if (Array.isArray(pair) && pair.length >= 2) absorbHeaders(pair[0], pair[1]);
          }
        } else if (typeof hdrs === 'object') {
          for (const [k, v] of Object.entries(hdrs)) absorbHeaders(k, v);
        }
      }
      const res = await origFetch.apply(this, arguments);
      try {
        if (url && (url.includes('account.guangyapan.com') || url.includes('/v1/auth/'))) {
          res.clone().json().then((json) => {
            absorbTokenPayload(json);
            scanLocalStorage();
            considerEmit();
          }).catch(() => {});
        }
      } catch (_) {}
      return res;
    };
  }

  const origOpen = XMLHttpRequest.prototype.open;
  const origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
  const origSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function(method, url) {
    this.__dsplayUrl = typeof url === 'string' ? url : '';
    return origOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
    absorbHeaders(name, value);
    return origSetHeader.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function() {
    this.addEventListener('load', () => {
      try {
        const url = this.__dsplayUrl || '';
        if ((url.includes('account.guangyapan.com') || url.includes('/v1/auth/')) && this.responseText) {
          absorbTokenPayload(JSON.parse(this.responseText));
          scanLocalStorage();
          considerEmit();
        }
      } catch (_) {}
    });
    return origSend.apply(this, arguments);
  };

  setInterval(scanLocalStorage, 800);
  scanLocalStorage();
})();
''';
}

/// Validates a captured 光鸭云盘 token payload via `/v1/user/me` and builds a mount grant.
Future<OAuthDriveGrant> buildGuangyapanGrantFromCapture({
  required http.Client httpClient,
  required Map<String, dynamic> raw,
  DateTime? now,
}) async {
  final accessToken = _str(raw['access_token']);
  if (accessToken.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '未捕获到光鸭云盘访问令牌，请重试登录');
  }
  final refreshToken = _str(raw['refresh_token']);
  final clientId = _str(raw['client_id']).isNotEmpty ? _str(raw['client_id']) : guangyapanDefaultClientId;
  final normalizedDevice = guangyapanNormalizeDeviceId(_str(raw['device_id']));
  final deviceId = normalizedDevice.isNotEmpty ? normalizedDevice : guangyapanGenerateDeviceId();
  final deviceSign = _str(raw['device_sign']).isNotEmpty ? _str(raw['device_sign']) : 'wdi10.$deviceId';

  final headers = guangyapanAccountHeaders(
    clientId: clientId,
    deviceId: deviceId,
    deviceSign: deviceSign,
    accessToken: accessToken,
  );
  final meResp = await _sendRaw(httpClient, 'GET', Uri.parse('$guangyapanAccountBaseUrl/v1/user/me'), headers: headers);
  if (meResp.statusCode == 401 || meResp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '光鸭云盘登录凭据无效，请重试');
  }
  if (meResp.statusCode ~/ 100 != 2) {
    throw StorageException(StorageErrorKind.other, '校验光鸭云盘账号失败 (${meResp.statusCode})');
  }

  final me = _decodeJsonMap(meResp, '光鸭云盘返回了无效的用户信息');
  final sub = _str(me['sub']).isNotEmpty ? _str(me['sub']) : _str(raw['sub']);
  if (sub.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '光鸭云盘未返回账号标识');
  }
  final label = _firstNonEmpty([_str(me['nickname']), _str(me['name']), _str(me['phone_number']), sub]);

  final current = now ?? clock.now();
  final nowUnix = current.millisecondsSinceEpoch ~/ 1000;
  final rawExpiresAt = _intOrNull(raw['expires_at']) ?? 0;
  final expiresIn = _intOrNull(raw['expires_in']) ?? 0;
  final expiresAt = rawExpiresAt > 100000000000
      ? rawExpiresAt ~/ 1000
      : (rawExpiresAt > 0 ? rawExpiresAt : (expiresIn > 0 ? nowUnix + expiresIn : 0));

  return OAuthDriveGrant(
    provider: 'guangyapan',
    subject: sub,
    label: label,
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: expiresAt,
    issuedAt: expiresAt > 0 ? nowUnix : 0,
    clientId: clientId,
    deviceId: deviceId,
    deviceSign: deviceSign,
    tokenSource: OAuthDriveGrant.tokenSourceDirect,
  );
}

/// Refreshes a 光鸭云盘 grant via `POST https://account.guangyapan.com/v1/auth/token`.
Future<OAuthDriveGrant> guangyapanRefreshGrant({
  required http.Client httpClient,
  required OAuthDriveGrant stale,
  DateTime? now,
}) async {
  if (stale.refreshToken.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '光鸭云盘缺少刷新令牌，请重新登录');
  }
  final clientId = stale.clientId.isNotEmpty ? stale.clientId : guangyapanDefaultClientId;
  final normalizedDevice = guangyapanNormalizeDeviceId(stale.deviceId);
  final deviceId = normalizedDevice.isNotEmpty ? normalizedDevice : guangyapanGenerateDeviceId();
  final deviceSign = stale.deviceSign.isNotEmpty ? stale.deviceSign : 'wdi10.$deviceId';

  final resp = await _sendRaw(
    httpClient,
    'POST',
    Uri.parse('$guangyapanAccountBaseUrl/v1/auth/token'),
    headers: guangyapanAccountHeaders(clientId: clientId, deviceId: deviceId, deviceSign: deviceSign),
    body: jsonEncode({'client_id': clientId, 'grant_type': 'refresh_token', 'refresh_token': stale.refreshToken}),
  );

  final map = _tryDecodeJsonMap(utf8.decode(resp.bodyBytes, allowMalformed: true));
  final errorStr = _str(map?['error']);
  final nextAccessToken = _str(map?['access_token']);
  if (resp.statusCode ~/ 100 != 2 || errorStr.isNotEmpty || nextAccessToken.isEmpty) {
    final desc = _str(map?['error_description']);
    throw StorageException(
      StorageErrorKind.unauthorized,
      desc.isNotEmpty ? '光鸭云盘授权刷新失败 ($desc)，请重新登录' : '光鸭云盘授权已过期，请重新登录',
    );
  }
  final nextRefreshToken = _str(map?['refresh_token']).isNotEmpty ? _str(map?['refresh_token']) : stale.refreshToken;
  final current = now ?? clock.now();
  final nowUnix = current.millisecondsSinceEpoch ~/ 1000;
  final expiresIn = _intOrNull(map?['expires_in']) ?? 0;
  final expiresAt = expiresIn > 0 ? nowUnix + expiresIn : 0;

  return stale.copyWith(
    accessToken: nextAccessToken,
    refreshToken: nextRefreshToken,
    expiresAt: expiresAt,
    issuedAt: expiresAt > 0 ? nowUnix : 0,
    clientId: clientId,
    deviceId: deviceId,
    deviceSign: deviceSign,
  );
}

Future<DirectDrivePage> guangyapanListPage({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String parentId,
  required int page,
}) async {
  final o = await _postApi(
    httpClient,
    grant,
    '/userres/v1/file/get_file_list',
    body: {'parentId': parentId, 'page': page, 'pageSize': _guangyapanPageSize, 'orderBy': 3, 'sortType': 1},
  );

  final data = _asMap(o['data']) ?? const <String, dynamic>{};
  final rawList = _asList(data['list']) ?? const <dynamic>[];
  final total = _intOrNull(data['total']) ?? 0;

  final items = <DirectDriveItem>[];
  for (final raw in rawList) {
    final f = _asMap(raw);
    if (f == null) continue;
    final id = _str(f['fileId']);
    final name = _str(f['fileName']);
    if (id.isEmpty || name.isEmpty || name == '.' || name == '..' || name.contains('/') || name.contains('\\')) {
      continue;
    }
    final isDir = _intOrNull(f['resType']) == 2;
    items.add((
      id: id,
      name: name,
      isDirectory: isDir,
      size: isDir ? null : _intOrNull(f['fileSize']),
      modifiedAt: _unixSeconds(f['utime']),
      createdAt: _unixSeconds(f['ctime']),
    ));
  }

  final hasMore = rawList.length >= _guangyapanPageSize && (total <= 0 || (page + 1) * _guangyapanPageSize < total);
  return (items: items, nextCursor: hasMore ? '${page + 1}' : null);
}

Future<StorageLink> guangyapanResolveLink({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String fileId,
}) async {
  final o = await _postApi(httpClient, grant, '/nd.bizuserres.s/v1/get_res_download_url', body: {'fileId': fileId});
  final data = _asMap(o['data']) ?? const <String, dynamic>{};
  final rawUrl = _str(data['signedURL']).isNotEmpty ? _str(data['signedURL']) : _str(data['downloadUrl']);
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || uri.host.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '光鸭云盘未返回有效的下载地址');
  }
  return StorageLink(uri);
}

Future<DriveAccountSnapshot> guangyapanProbeAccount({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
}) async {
  final o = await _postApi(httpClient, grant, '/nd.bizassets.s/v1/get_assets');
  final data = _asMap(o['data']) ?? const <String, dynamic>{};
  final used = _nonNegIntOrNull(data['usedSpaceSize']);
  final total = _posIntOrNull(data['totalSpaceSize']);
  return DriveAccountSnapshot(usedBytes: used, totalBytes: total);
}

Future<Map<String, dynamic>> _postApi(
  http.Client httpClient,
  OAuthDriveGrant grant,
  String path, {
  Map<String, dynamic>? body,
}) async {
  final headers = guangyapanApiHeaders(accessToken: grant.accessToken, deviceId: grant.deviceId);
  final resp = await _sendRaw(
    httpClient,
    'POST',
    Uri.parse('$guangyapanApiBaseUrl$path'),
    headers: headers,
    body: body == null ? null : jsonEncode(body),
  );
  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '光鸭云盘授权已失效');
  }
  if (resp.statusCode == 429) {
    throw const StorageException(StorageErrorKind.rateLimited, '光鸭云盘请求过于频繁，请稍后重试');
  }
  final map = _decodeJsonMap(resp, '光鸭云盘返回了无法解析的数据');
  final msg = _str(map['msg']);
  final code = _intOrNull(map['code']);
  if (code == 401 || code == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '光鸭云盘授权已失效');
  }
  final successMsg = _isSuccessMsg(msg);
  if (resp.statusCode ~/ 100 != 2 || !successMsg) {
    throw StorageException(StorageErrorKind.other, msg.isNotEmpty ? '光鸭云盘请求失败: $msg' : '光鸭云盘未能完成请求');
  }
  return map;
}

bool _isSuccessMsg(String msg) {
  final lower = msg.trim().toLowerCase();
  return lower.isEmpty || lower == 'ok' || lower == 'success' || msg.trim() == '成功';
}

Future<http.Response> _sendRaw(
  http.Client client,
  String method,
  Uri uri, {
  Map<String, String>? headers,
  String? body,
}) async {
  final req = http.Request(method, uri);
  if (headers != null) req.headers.addAll(headers);
  if (body != null) req.body = body;
  try {
    final streamed = await client.send(req).timeout(_guangyapanTimeout);
    return await http.Response.fromStream(streamed).timeout(_guangyapanTimeout);
  } on TimeoutException {
    throw const StorageException(StorageErrorKind.network, '光鸭云盘请求超时，请检查网络连接');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接光鸭云盘服务器: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '光鸭云盘网络请求失败: ${e.message}');
  }
}

Map<String, dynamic> _decodeJsonMap(http.Response resp, String errorMessage) {
  final map = _tryDecodeJsonMap(utf8.decode(resp.bodyBytes, allowMalformed: true));
  if (map == null) {
    throw StorageException(StorageErrorKind.other, errorMessage);
  }
  return map;
}

Map<String, dynamic>? _tryDecodeJsonMap(String text) {
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
  } catch (_) {}
  return null;
}

DateTime? _unixSeconds(Object? raw) {
  final n = _intOrNull(raw);
  if (n == null || n <= 0) return null;
  final ms = n < 100000000000 ? n * 1000 : n;
  return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}

String _firstNonEmpty(List<String> values) {
  for (final v in values) {
    if (v.trim().isNotEmpty) return v.trim();
  }
  return '';
}

Map<String, dynamic>? _asMap(Object? value) =>
    value is Map<String, dynamic> ? value : (value is Map ? value.cast<String, dynamic>() : null);

List<dynamic>? _asList(Object? value) => value is List ? value : null;

String _str(Object? value) => switch (value) {
  final String s => s.trim(),
  final num n => n.toString(),
  _ => '',
};

int? _intOrNull(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s.trim()),
  _ => null,
};

int? _nonNegIntOrNull(Object? value) {
  final n = _intOrNull(value);
  return n != null && n >= 0 ? n : null;
}

int? _posIntOrNull(Object? value) {
  final n = _intOrNull(value);
  return n != null && n > 0 ? n : null;
}
