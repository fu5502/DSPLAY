import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../oauth_drive_provider.dart';
import '../storage_driver.dart';
import 'oauth_drive_grant.dart';

/// Configuration for a cloud drive provider backed by an OpenList APIPages node.
class OplistProviderSpec {
  const OplistProviderSpec({
    required this.provider,
    required this.routePrefix,
    required this.driverTxt,
    this.defaultOrigin = OAuthDriveGrant.defaultOplistOrigin,
    this.includeSecretKeyParam = false,
  });

  final OAuthDriveProvider provider;
  final String routePrefix;
  final String driverTxt;
  final String defaultOrigin;
  final bool includeSecretKeyParam;
}

/// Providers currently enabled for OpenList WebView authorization & refresh.
const Map<OAuthDriveProvider, OplistProviderSpec> oplistProviderSpecs = {
  OAuthDriveProvider.aliyun: OplistProviderSpec(
    provider: OAuthDriveProvider.aliyun,
    routePrefix: 'alicloud',
    driverTxt: 'alicloud_go',
  ),
  OAuthDriveProvider.pan115: OplistProviderSpec(
    provider: OAuthDriveProvider.pan115,
    routePrefix: '115cloud',
    driverTxt: '115cloud_go',
  ),
  OAuthDriveProvider.pan123: OplistProviderSpec(
    provider: OAuthDriveProvider.pan123,
    routePrefix: '123cloud',
    driverTxt: '123cloud_oa',
  ),
  OAuthDriveProvider.oneDrivePersonal: OplistProviderSpec(
    provider: OAuthDriveProvider.oneDrivePersonal,
    routePrefix: 'onedrive',
    driverTxt: 'onedrive_go',
  ),
  OAuthDriveProvider.baidu: OplistProviderSpec(
    provider: OAuthDriveProvider.baidu,
    routePrefix: 'baiduyun',
    driverTxt: 'baiduyun_go',
    includeSecretKeyParam: true,
  ),
};

OplistProviderSpec? oplistSpecFor(OAuthDriveProvider provider) => oplistProviderSpecs[provider];

OplistProviderSpec? oplistSpecForId(String providerId) {
  final provider = OAuthDriveProvider.fromId(providerId);
  if (provider == null) return null;
  return oplistSpecFor(provider);
}

/// Test hook to inject a mock [http.Client] for OpenList identity/refresh calls.
@visibleForTesting
http.Client Function()? debugOplistHttpClientFactory;

/// Creates an HTTP client for OpenList operations, using [debugOplistHttpClientFactory] when set.
http.Client createOplistHttpClient() => debugOplistHttpClientFactory?.call() ?? http.Client();

const Duration _oplistRequestTimeout = Duration(seconds: 20);
const String _driveUserAgent = 'DSPLAY/1.0';
const String _aliyunDriveInfoEndpoint = 'https://openapi.alipan.com/adrive/v1.0/user/getDriveInfo';
const String _pan115UserInfoEndpoint = 'https://proapi.115.com/open/user/info';
const String _pan123UserInfoEndpoint = 'https://open-api.123pan.com/api/v1/user/info';
const String _graphDriveEndpoint = 'https://graph.microsoft.com/v1.0/me/drive';
const String _baiduNasEndpoint = 'https://pan.baidu.com/rest/2.0/xpan/nas';

String normalizeOplistOrigin(String? raw) {
  final trimmed = raw?.trim().replaceFirst(RegExp(r'/+$'), '') ?? '';
  return trimmed.isNotEmpty ? trimmed : OAuthDriveGrant.defaultOplistOrigin;
}

Uri buildOplistBootstrapUri(String origin) {
  final normalized = normalizeOplistOrigin(origin);
  return Uri.parse('$normalized/?__dsplay_auth=1');
}

String buildOplistRequestsPath(OplistProviderSpec spec) {
  final secretPart = spec.includeSecretKeyParam ? '&secret_key=' : '';
  return '/${spec.routePrefix}/requests'
      '?driver_txt=${Uri.encodeQueryComponent(spec.driverTxt)}'
      '&server_use=true'
      '&client_uid='
      '&client_key='
      '$secretPart';
}

Uri buildOplistRenewUri(String origin, OplistProviderSpec spec, String refreshToken, {String? driverTxtOverride}) {
  final normalized = normalizeOplistOrigin(origin);
  final driverTxt = (driverTxtOverride != null && driverTxtOverride.trim().isNotEmpty)
      ? driverTxtOverride.trim()
      : spec.driverTxt;
  final secretPart = spec.includeSecretKeyParam ? '&secret_key=' : '';
  return Uri.parse(
    '$normalized/${spec.routePrefix}/renewapi'
    '?refresh_ui=${Uri.encodeQueryComponent(refreshToken)}'
    '&server_use=true'
    '&driver_txt=${Uri.encodeQueryComponent(driverTxt)}'
    '&client_uid='
    '&client_key='
    '$secretPart',
  );
}

/// Extracts the `#<base64>` payload fragment when [rawUrl] matches [expectedOrigin].
///
/// Intermediate OAuth steps (such as `/alicloud/callback?code=...`) return `null`
/// so the WebView lets the server complete token exchange and redirect to `/#<base64>`.
String? tryExtractOplistCallbackFragment(String rawUrl, String expectedOrigin) {
  final uri = Uri.tryParse(rawUrl);
  final originUri = Uri.tryParse(normalizeOplistOrigin(expectedOrigin));
  if (uri == null || originUri == null) return null;
  if (!_sameOrigin(uri, originUri)) return null;
  if (uri.path.isNotEmpty && uri.path != '/' && uri.path != '/index.html') return null;
  final fragment = uri.fragment.trim();
  if (fragment.isEmpty) return null;
  return fragment;
}

bool _sameOrigin(Uri a, Uri b) {
  if (a.scheme.toLowerCase() != b.scheme.toLowerCase()) return false;
  if (a.host.toLowerCase() != b.host.toLowerCase()) return false;
  return _effectivePort(a) == _effectivePort(b);
}

int _effectivePort(Uri uri) {
  if (uri.hasPort) return uri.port;
  return switch (uri.scheme.toLowerCase()) {
    'https' => 443,
    'http' => 80,
    _ => -1,
  };
}

class OplistCallbackPayload {
  const OplistCallbackPayload({required this.accessToken, required this.refreshToken, this.expiresIn = 0});

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
}

OplistCallbackPayload parseOplistCallbackFragment(String rawFragment) {
  var cleaned = rawFragment.trim();
  if (cleaned.startsWith('#')) {
    cleaned = cleaned.substring(1).trim();
  }
  if (cleaned.isEmpty) {
    throw const FormatException('授权回调内容为空');
  }

  List<int> decodedBytes;
  try {
    decodedBytes = base64.decode(base64.normalize(cleaned));
  } on FormatException {
    final uriDecoded = Uri.decodeComponent(cleaned);
    decodedBytes = base64.decode(base64.normalize(uriDecoded));
  }

  final dynamic decoded = jsonDecode(utf8.decode(decodedBytes));
  if (decoded is! Map) {
    throw const FormatException('授权回调数据格式无效');
  }
  final map = decoded.cast<String, dynamic>();
  final errorMessage = _str(map['message_err']).trim();
  if (errorMessage.isNotEmpty) {
    throw StateError(errorMessage);
  }
  final accessToken = _str(map['access_token']).trim();
  if (accessToken.isEmpty) {
    throw const FormatException('授权回调缺少访问令牌');
  }
  final refreshToken = _str(map['refresh_token']).trim();
  final expiresIn = _int(map['expires_in']);
  return OplistCallbackPayload(
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresIn: expiresIn > 0 ? expiresIn : 0,
  );
}

({int expiresAt, int issuedAt}) parseJwtTimestamps(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return (expiresAt: 0, issuedAt: 0);
  try {
    final payloadBytes = base64.decode(base64.normalize(parts[1]));
    final decoded = jsonDecode(utf8.decode(payloadBytes));
    if (decoded is! Map) return (expiresAt: 0, issuedAt: 0);
    final exp = _int(decoded['exp']);
    final iat = _int(decoded['iat']);
    return (expiresAt: exp > 0 ? exp : 0, issuedAt: iat > 0 ? iat : 0);
  } catch (_) {
    return (expiresAt: 0, issuedAt: 0);
  }
}

/// Document-start script for `desktop_webview_window`.
///
/// Runs the `/requests` fetch inside the `api.oplist.org` origin so `Set-Cookie`
/// (`driver_txt`, `server_use`) stays inside WebView's own cookie jar for `/callback`,
/// then reports `#<base64>` hash updates or `/callback` JSON errors via `window.desktopWebview`.
String buildOplistDesktopInitScript(String origin, OplistProviderSpec spec) {
  final normalizedOrigin = normalizeOplistOrigin(origin);
  final requestsPath = buildOplistRequestsPath(spec);
  final callbackPath = '/${spec.routePrefix}/callback';
  final loadingText = '正在前往${spec.provider.label}授权页面…';
  return '''
(() => {
  const EXPECTED_ORIGIN = ${jsonEncode(normalizedOrigin)};
  const REQUESTS_PATH = ${jsonEncode(requestsPath)};
  const CALLBACK_PATH = ${jsonEncode(callbackPath)};
  const LOADING_TEXT = ${jsonEncode(loadingText)};

  if (location.origin !== EXPECTED_ORIGIN) return;

  const post = (name, data) => {
    try {
      if (window.desktopWebview && typeof window.desktopWebview.postMessage === 'function') {
        window.desktopWebview.postMessage(name, data);
      }
    } catch (_) {}
  };

  let reportedHash = '';
  const checkHash = () => {
    const h = location.hash || '';
    if (h.length > 1 && h !== reportedHash) {
      reportedHash = h;
      post('oplist_callback', h.slice(1));
      return true;
    }
    return false;
  };

  if (checkHash()) return;
  window.addEventListener('hashchange', checkHash);

  if (location.pathname.endsWith(CALLBACK_PATH)) {
    window.addEventListener('DOMContentLoaded', () => {
      try {
        const text = (document.body && document.body.innerText || '').trim();
        if (!text) return;
        const parsed = JSON.parse(text);
        if (parsed && typeof parsed.text === 'string' && parsed.text.trim()) {
          post('oplist_error', parsed.text.trim());
        }
      } catch (_) {}
    });
    return;
  }

  if (location.search.includes('__dsplay_auth=1') && !window.__dsplayOplistStarted) {
    window.__dsplayOplistStarted = true;
    const renderLoading = () => {
      if (!document.body) return;
      document.body.innerHTML = '';
      document.body.style.cssText = 'margin:0;min-height:100vh;display:grid;place-items:center;font-family:sans-serif;background:#111318;color:#e5e7eb;';
      const box = document.createElement('div');
      box.style.cssText = 'font-size:15px;opacity:0.9;';
      box.textContent = LOADING_TEXT;
      document.body.appendChild(box);
    };
    if (document.body) {
      renderLoading();
    } else {
      window.addEventListener('DOMContentLoaded', renderLoading, { once: true });
    }
    fetch(REQUESTS_PATH, { credentials: 'include' })
      .then(async (res) => {
        const bodyText = await res.text();
        let data = null;
        try { data = JSON.parse(bodyText); } catch (_) {}
        if (!res.ok || !data || typeof data.text !== 'string' || !data.text.trim()) {
          throw new Error((data && data.text) || ('请求授权地址失败 (' + res.status + ')'));
        }
        location.replace(data.text.trim());
      })
      .catch((err) => {
        post('oplist_error', String((err && err.message) || err || '请求授权地址失败'));
      });
  }
})();
''';
}

/// Page-finished bootstrap script for `webview_flutter` on Android / iOS.
String buildOplistMobileBootstrapJs(OplistProviderSpec spec) {
  final requestsPath = buildOplistRequestsPath(spec);
  final loadingText = '正在前往${spec.provider.label}授权页面…';
  return '''
(() => {
  const post = (type, payload) => {
    try {
      if (window.DSPLAYOplist && typeof window.DSPLAYOplist.postMessage === 'function') {
        window.DSPLAYOplist.postMessage(JSON.stringify({ type, payload }));
      }
    } catch (_) {}
  };
  if (location.hash && location.hash.length > 1) {
    post('callback', location.hash.slice(1));
    return;
  }
  if (window.__dsplayOplistStarted) return;
  window.__dsplayOplistStarted = true;
  if (document.body) {
    document.body.innerHTML = '';
    document.body.style.cssText = 'margin:0;min-height:100vh;display:grid;place-items:center;font-family:sans-serif;background:#111318;color:#e5e7eb;';
    const box = document.createElement('div');
    box.style.cssText = 'font-size:15px;opacity:0.9;';
    box.textContent = ${jsonEncode(loadingText)};
    document.body.appendChild(box);
  }
  fetch(${jsonEncode(requestsPath)}, { credentials: 'include' })
    .then(async (res) => {
      const bodyText = await res.text();
      let data = null;
      try { data = JSON.parse(bodyText); } catch (_) {}
      if (!res.ok || !data || typeof data.text !== 'string' || !data.text.trim()) {
        throw new Error((data && data.text) || ('请求授权地址失败 (' + res.status + ')'));
      }
      location.replace(data.text.trim());
    })
    .catch((err) => {
      post('error', String((err && err.message) || err || '请求授权地址失败'));
    });
})();
''';
}

/// Page-finished inspection script for `webview_flutter` on callback / redirect pages.
String buildOplistMobileInspectJs(OplistProviderSpec spec) {
  final callbackPath = '/${spec.routePrefix}/callback';
  return '''
(() => {
  const post = (type, payload) => {
    try {
      if (window.DSPLAYOplist && typeof window.DSPLAYOplist.postMessage === 'function') {
        window.DSPLAYOplist.postMessage(JSON.stringify({ type, payload }));
      }
    } catch (_) {}
  };
  if (location.hash && location.hash.length > 1) {
    post('callback', location.hash.slice(1));
    return;
  }
  if (location.pathname.endsWith(${jsonEncode(callbackPath)})) {
    try {
      const text = (document.body && document.body.innerText || '').trim();
      if (!text) return;
      const parsed = JSON.parse(text);
      if (parsed && typeof parsed.text === 'string' && parsed.text.trim()) {
        post('error', parsed.text.trim());
      }
    } catch (_) {}
  }
})();
''';
}

Future<OAuthDriveGrant> fetchOplistIdentityAndBuildGrant({
  required http.Client httpClient,
  required OplistProviderSpec spec,
  required OplistCallbackPayload tokens,
  required String origin,
  String? driverTxtOverride,
  DateTime? now,
}) async {
  final providerLabel = spec.provider.label;
  final Map<String, dynamic> map;
  switch (spec.provider) {
    case OAuthDriveProvider.aliyun:
      map = await _requestIdentityJson(
        httpClient: httpClient,
        method: 'POST',
        uri: Uri.parse(_aliyunDriveInfoEndpoint),
        providerLabel: providerLabel,
        headers: {
          'Authorization': 'Bearer ${tokens.accessToken}',
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: '{}',
      );
    case OAuthDriveProvider.pan115:
      map = await _requestIdentityJson(
        httpClient: httpClient,
        method: 'GET',
        uri: Uri.parse(_pan115UserInfoEndpoint),
        providerLabel: providerLabel,
        headers: {
          'Authorization': 'Bearer ${tokens.accessToken}',
          'User-Agent': _driveUserAgent,
          'Accept': 'application/json',
        },
      );
    case OAuthDriveProvider.pan123:
      map = await _requestIdentityJson(
        httpClient: httpClient,
        method: 'GET',
        uri: Uri.parse(_pan123UserInfoEndpoint),
        providerLabel: providerLabel,
        headers: {
          'Authorization': 'Bearer ${tokens.accessToken}',
          'Platform': 'open_platform',
          'Accept': 'application/json',
        },
      );
    case OAuthDriveProvider.oneDrivePersonal:
      map = await _requestIdentityJson(
        httpClient: httpClient,
        method: 'GET',
        uri: Uri.parse(_graphDriveEndpoint),
        providerLabel: providerLabel,
        headers: {'Authorization': 'Bearer ${tokens.accessToken}', 'Accept': 'application/json'},
      );
    case OAuthDriveProvider.baidu:
      map = await _requestIdentityJson(
        httpClient: httpClient,
        method: 'GET',
        uri: Uri.parse(
          _baiduNasEndpoint,
        ).replace(queryParameters: {'method': 'uinfo', 'access_token': tokens.accessToken}),
        providerLabel: providerLabel,
        headers: const {'Accept': 'application/json'},
      );
    case OAuthDriveProvider.quarkFn:
    case OAuthDriveProvider.pan189:
    case OAuthDriveProvider.guangyapan:
    case OAuthDriveProvider.pan139:
      throw StorageException(StorageErrorKind.unsupported, 'OpenList 暂不支持 ${spec.provider.label} 身份校验');
  }

  final String subject;
  final String label;
  var space = '';

  switch (spec.provider) {
    case OAuthDriveProvider.aliyun:
      subject = _str(map['user_id']).trim();
      if (subject.isEmpty) {
        throw const StorageException(StorageErrorKind.other, '未能获取阿里云盘账号标识');
      }
      space = _firstNonEmpty([_str(map['default_drive_id']), _str(map['resource_drive_id'])]);
      if (space.isEmpty) {
        throw const StorageException(StorageErrorKind.other, '未能获取阿里云盘空间标识');
      }
      label = _firstNonEmpty([_str(map['name']), _str(map['nick_name']), _str(map['user_name']), subject]);

    case OAuthDriveProvider.pan115:
      final code = _str(map['code']).trim();
      if (map['state'] == false) {
        if (code == '99' || code.startsWith('401')) {
          throw StorageException(StorageErrorKind.unauthorized, '$providerLabel授权凭据无效，请重新授权');
        }
        throw StorageException(StorageErrorKind.other, '获取$providerLabel账号信息失败');
      }
      final data = _asMap(map['data']) ?? const <String, dynamic>{};
      subject = _str(data['user_id']).trim();
      if (subject.isEmpty) {
        throw StorageException(StorageErrorKind.other, '未能获取$providerLabel账号标识');
      }
      label = _firstNonEmpty([_str(data['user_name']), subject]);

    case OAuthDriveProvider.pan123:
      final code = _str(map['code']).trim();
      if (code.isNotEmpty && code != '0') {
        if (code == '401') {
          throw StorageException(StorageErrorKind.unauthorized, '$providerLabel授权凭据无效，请重新授权');
        }
        throw StorageException(StorageErrorKind.other, '获取$providerLabel账号信息失败');
      }
      final data = _asMap(map['data']) ?? const <String, dynamic>{};
      subject = _str(data['uid']).trim();
      if (subject.isEmpty) {
        throw StorageException(StorageErrorKind.other, '未能获取$providerLabel账号标识');
      }
      label = _firstNonEmpty([_str(data['nickname']), subject]);

    case OAuthDriveProvider.oneDrivePersonal:
      subject = _str(map['id']).trim();
      if (subject.isEmpty) {
        throw StorageException(StorageErrorKind.other, '未能获取$providerLabel账号标识');
      }
      final owner = _asMap(map['owner']);
      final user = _asMap(owner?['user']);
      label = _firstNonEmpty([_str(user?['displayName']), subject]);

    case OAuthDriveProvider.baidu:
      final errno = _str(map['errno']).trim();
      final errorCode = _str(map['error_code']).trim();
      if (errno == '-6' || errno == '111' || errno == '11001' || errorCode == '110' || errorCode == '111') {
        throw StorageException(StorageErrorKind.unauthorized, '$providerLabel授权凭据无效，请重新授权');
      }
      if ((errno.isNotEmpty && errno != '0') || (errorCode.isNotEmpty && errorCode != '0')) {
        throw StorageException(StorageErrorKind.other, '获取$providerLabel账号信息失败');
      }
      subject = _str(map['uk']).trim();
      if (subject.isEmpty) {
        throw StorageException(StorageErrorKind.other, '未能获取$providerLabel账号标识');
      }
      label = _firstNonEmpty([_str(map['netdisk_name']), _str(map['baidu_name']), subject]);

    case OAuthDriveProvider.quarkFn:
    case OAuthDriveProvider.pan189:
    case OAuthDriveProvider.guangyapan:
    case OAuthDriveProvider.pan139:
      throw StorageException(StorageErrorKind.unsupported, 'OpenList 暂不支持 ${spec.provider.label} 身份校验');
  }

  final currentUnix = (now ?? clock.now()).millisecondsSinceEpoch ~/ 1000;
  final timestamps = _resolveGrantTimestamps(
    expiresIn: tokens.expiresIn,
    accessToken: tokens.accessToken,
    nowUnix: currentUnix,
  );
  final effectiveDriver = (driverTxtOverride != null && driverTxtOverride.trim().isNotEmpty)
      ? driverTxtOverride.trim()
      : spec.driverTxt;

  return OAuthDriveGrant(
    provider: spec.provider.id,
    subject: subject,
    label: label,
    accessToken: tokens.accessToken,
    refreshToken: tokens.refreshToken,
    expiresAt: timestamps.expiresAt,
    issuedAt: timestamps.issuedAt,
    space: space,
    tokenSource: OAuthDriveGrant.tokenSourceOplist,
    oplistDriver: effectiveDriver,
    oplistOrigin: normalizeOplistOrigin(origin),
  );
}

Future<OAuthDriveGrant> fetchAliyunIdentityAndBuildGrant({
  required http.Client httpClient,
  required OplistCallbackPayload tokens,
  required String origin,
  required String driverTxt,
  DateTime? now,
}) {
  return fetchOplistIdentityAndBuildGrant(
    httpClient: httpClient,
    spec: oplistProviderSpecs[OAuthDriveProvider.aliyun]!,
    tokens: tokens,
    origin: origin,
    driverTxtOverride: driverTxt,
    now: now,
  );
}

Future<Map<String, dynamic>> _requestIdentityJson({
  required http.Client httpClient,
  required String method,
  required Uri uri,
  required String providerLabel,
  required Map<String, String> headers,
  String? body,
}) async {
  final http.Response resp;
  try {
    resp = switch (method) {
      'POST' => await httpClient.post(uri, headers: headers, body: body).timeout(_oplistRequestTimeout),
      _ => await httpClient.get(uri, headers: headers).timeout(_oplistRequestTimeout),
    };
  } on TimeoutException {
    throw StorageException(StorageErrorKind.network, '获取$providerLabel账号信息超时，请重试');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接$providerLabel服务器: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '获取$providerLabel账号信息失败: ${e.message}');
  }

  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw StorageException(StorageErrorKind.unauthorized, '$providerLabel授权凭据无效，请重新授权');
  }
  if (resp.statusCode == 429) {
    throw StorageException(StorageErrorKind.rateLimited, '$providerLabel请求受限，请稍后重试');
  }

  final dynamic decoded;
  try {
    decoded = jsonDecode(utf8.decode(resp.bodyBytes));
  } catch (_) {
    throw StorageException(StorageErrorKind.other, '$providerLabel返回了无法解析的账号信息');
  }
  if (resp.statusCode ~/ 100 != 2 || decoded is! Map) {
    throw StorageException(StorageErrorKind.other, '获取$providerLabel账号信息失败');
  }
  return decoded.cast<String, dynamic>();
}

Future<OAuthDriveGrant> refreshOplistGrant({
  required http.Client httpClient,
  required OAuthDriveGrant stale,
  bool allowTestUrls = false,
  DateTime? now,
}) async {
  final spec = oplistSpecForId(stale.provider);
  if (spec == null) {
    throw StorageException(StorageErrorKind.unsupported, '不支持通过 OpenList 刷新 ${stale.provider} 授权');
  }

  final origin = normalizeOplistOrigin(stale.effectiveOplistOrigin);
  final originUri = Uri.tryParse(origin);
  if (originUri == null || !_isAllowedOplistUri(originUri, allowTestUrls: allowTestUrls)) {
    throw const StorageException(StorageErrorKind.other, 'OpenList 授权服务地址无效');
  }

  final renewUri = buildOplistRenewUri(origin, spec, stale.refreshToken, driverTxtOverride: stale.oplistDriver);

  final http.Response resp;
  try {
    resp = await httpClient.get(renewUri, headers: const {'Accept': 'application/json'}).timeout(_oplistRequestTimeout);
  } on TimeoutException {
    throw const StorageException(StorageErrorKind.network, '连接 OpenList 刷新网盘授权超时');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接 OpenList 刷新网盘授权: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '刷新网盘授权请求失败: ${e.message}');
  }

  if (resp.statusCode == 429) {
    throw const StorageException(StorageErrorKind.rateLimited, '网盘刷新请求受限，请稍后重试');
  }
  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效，请重新授权');
  }

  Map<String, dynamic>? body;
  try {
    final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
    if (decoded is Map) {
      body = decoded.cast<String, dynamic>();
    }
  } catch (_) {}

  if (resp.statusCode == 200) {
    final accessToken = _str(body?['access_token']).trim();
    if (accessToken.isEmpty) {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效，请重新授权');
    }
    final nextRefresh = _str(body?['refresh_token']).trim();
    final expiresIn = _int(body?['expires_in']);
    final currentUnix = (now ?? clock.now()).millisecondsSinceEpoch ~/ 1000;
    final timestamps = _resolveGrantTimestamps(expiresIn: expiresIn, accessToken: accessToken, nowUnix: currentUnix);
    return stale.copyWith(
      accessToken: accessToken,
      refreshToken: nextRefresh.isNotEmpty ? nextRefresh : stale.refreshToken,
      expiresAt: timestamps.expiresAt,
      issuedAt: timestamps.issuedAt,
      oplistOrigin: origin,
    );
  }

  final detail = _firstNonEmpty([
    _str(body?['text']),
    _str(body?['message']),
    _str(body?['error_description']),
    _str(body?['error']),
  ]);
  if (_looksUnauthorizedOplistError(detail)) {
    throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效，请重新授权');
  }
  throw StorageException(
    StorageErrorKind.network,
    detail.isNotEmpty ? 'OpenList 刷新授权失败: $detail' : 'OpenList 刷新授权失败 (${resp.statusCode})',
  );
}

bool _isAllowedOplistUri(Uri uri, {required bool allowTestUrls}) {
  if (allowTestUrls && uri.scheme == 'http' && (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
    return uri.userInfo.isEmpty;
  }
  return uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;
}

bool _looksUnauthorizedOplistError(String detail) {
  final lower = detail.toLowerCase();
  return lower.contains('invalid_grant') ||
      lower.contains('invalid_token') ||
      lower.contains('refreshtoken') ||
      lower.contains('refresh_token') ||
      lower.contains('tokenexpired') ||
      lower.contains('expired') ||
      lower.contains('invalidparameter') ||
      lower.contains('unauthorized') ||
      lower.contains('401') ||
      lower.contains('403');
}

({int expiresAt, int issuedAt}) _resolveGrantTimestamps({
  required int expiresIn,
  required String accessToken,
  required int nowUnix,
}) {
  if (expiresIn > 0) {
    return (expiresAt: nowUnix + expiresIn, issuedAt: nowUnix);
  }
  final jwt = parseJwtTimestamps(accessToken);
  if (jwt.expiresAt > 0) {
    return (expiresAt: jwt.expiresAt, issuedAt: jwt.issuedAt > 0 ? jwt.issuedAt : nowUnix);
  }
  return (expiresAt: 0, issuedAt: 0);
}

Map<String, dynamic>? _asMap(Object? value) =>
    value is Map<String, dynamic> ? value : (value is Map ? value.cast<String, dynamic>() : null);

String _firstNonEmpty(List<String> candidates) {
  for (final item in candidates) {
    final trimmed = item.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return '';
}

String _str(Object? value) => switch (value) {
  final String s => s,
  final num n => n.toString(),
  _ => '',
};

int _int(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s) ?? 0,
  _ => 0,
};
