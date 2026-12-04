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
  });

  final OAuthDriveProvider provider;
  final String routePrefix;
  final String driverTxt;
  final String defaultOrigin;
}

/// Providers currently enabled for OpenList WebView authorization & refresh.
const Map<OAuthDriveProvider, OplistProviderSpec> oplistProviderSpecs = {
  OAuthDriveProvider.aliyun: OplistProviderSpec(
    provider: OAuthDriveProvider.aliyun,
    routePrefix: 'alicloud',
    driverTxt: 'alicloud_go',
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
const String _aliyunDriveInfoEndpoint = 'https://openapi.alipan.com/adrive/v1.0/user/getDriveInfo';

String normalizeOplistOrigin(String? raw) {
  final trimmed = raw?.trim().replaceFirst(RegExp(r'/+$'), '') ?? '';
  return trimmed.isNotEmpty ? trimmed : OAuthDriveGrant.defaultOplistOrigin;
}

Uri buildOplistBootstrapUri(String origin) {
  final normalized = normalizeOplistOrigin(origin);
  return Uri.parse('$normalized/?__ttplay_auth=1');
}

String buildOplistRequestsPath(OplistProviderSpec spec) {
  return '/${spec.routePrefix}/requests'
      '?driver_txt=${Uri.encodeQueryComponent(spec.driverTxt)}'
      '&server_use=true'
      '&client_uid='
      '&client_key=';
}

Uri buildOplistRenewUri(String origin, OplistProviderSpec spec, String refreshToken, {String? driverTxtOverride}) {
  final normalized = normalizeOplistOrigin(origin);
  final driverTxt = (driverTxtOverride != null && driverTxtOverride.trim().isNotEmpty)
      ? driverTxtOverride.trim()
      : spec.driverTxt;
  return Uri.parse(
    '$normalized/${spec.routePrefix}/renewapi'
    '?refresh_ui=${Uri.encodeQueryComponent(refreshToken)}'
    '&server_use=true'
    '&driver_txt=${Uri.encodeQueryComponent(driverTxt)}'
    '&client_uid='
    '&client_key=',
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

  if (location.search.includes('__ttplay_auth=1') && !window.__ttplayOplistStarted) {
    window.__ttplayOplistStarted = true;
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
      if (window.TtplayOplist && typeof window.TtplayOplist.postMessage === 'function') {
        window.TtplayOplist.postMessage(JSON.stringify({ type, payload }));
      }
    } catch (_) {}
  };
  if (location.hash && location.hash.length > 1) {
    post('callback', location.hash.slice(1));
    return;
  }
  if (window.__ttplayOplistStarted) return;
  window.__ttplayOplistStarted = true;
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
      if (window.TtplayOplist && typeof window.TtplayOplist.postMessage === 'function') {
        window.TtplayOplist.postMessage(JSON.stringify({ type, payload }));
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

Future<OAuthDriveGrant> fetchAliyunIdentityAndBuildGrant({
  required http.Client httpClient,
  required OplistCallbackPayload tokens,
  required String origin,
  required String driverTxt,
  DateTime? now,
}) async {
  final http.Response resp;
  try {
    resp = await httpClient
        .post(
          Uri.parse(_aliyunDriveInfoEndpoint),
          headers: {
            'Authorization': 'Bearer ${tokens.accessToken}',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: '{}',
        )
        .timeout(_oplistRequestTimeout);
  } on TimeoutException {
    throw const StorageException(StorageErrorKind.network, '获取阿里云盘账号信息超时，请重试');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接阿里云盘服务器: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '获取阿里云盘账号信息失败: ${e.message}');
  }

  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '阿里云盘授权凭据无效，请重新授权');
  }
  if (resp.statusCode == 429) {
    throw const StorageException(StorageErrorKind.rateLimited, '阿里云盘请求受限，请稍后重试');
  }

  final dynamic decoded;
  try {
    decoded = jsonDecode(utf8.decode(resp.bodyBytes));
  } catch (_) {
    throw const StorageException(StorageErrorKind.other, '阿里云盘返回了无法解析的账号信息');
  }
  if (resp.statusCode ~/ 100 != 2 || decoded is! Map) {
    throw const StorageException(StorageErrorKind.other, '获取阿里云盘账号信息失败');
  }
  final map = decoded.cast<String, dynamic>();
  final subject = _str(map['user_id']).trim();
  if (subject.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '未能获取阿里云盘账号标识');
  }
  final space = _firstNonEmpty([_str(map['default_drive_id']), _str(map['resource_drive_id'])]);
  if (space.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '未能获取阿里云盘空间标识');
  }
  final label = _firstNonEmpty([_str(map['name']), _str(map['nick_name']), _str(map['user_name']), subject]);

  final currentUnix = (now ?? clock.now()).millisecondsSinceEpoch ~/ 1000;
  final timestamps = _resolveGrantTimestamps(
    expiresIn: tokens.expiresIn,
    accessToken: tokens.accessToken,
    nowUnix: currentUnix,
  );

  return OAuthDriveGrant(
    provider: OAuthDriveProvider.aliyun.id,
    subject: subject,
    label: label,
    accessToken: tokens.accessToken,
    refreshToken: tokens.refreshToken,
    expiresAt: timestamps.expiresAt,
    issuedAt: timestamps.issuedAt,
    space: space,
    tokenSource: OAuthDriveGrant.tokenSourceOplist,
    oplistDriver: driverTxt.trim(),
    oplistOrigin: normalizeOplistOrigin(origin),
  );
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
