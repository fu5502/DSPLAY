import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../http_range_reader.dart';
import '../storage_driver.dart';
import 'oauth_drive_grant.dart';
import 'pan189_api.dart' show DirectDriveItem, DirectDrivePage;

const String pan139WebLoginUrl = 'https://yun.139.com/w/';
const String pan139RoutePolicyUrl = 'https://user-njs.yun.139.com/user/route/qryRoutePolicy';
const String pan139QuotaDetailUrl = 'https://user-njs.yun.139.com/user/disk/quota/detail';
const String pan139RefreshTokenUrl = 'https://aas.caiyun.feixin.10086.cn:443/tellin/authTokenRefresh.do';
const String pan139RootFolderId = '/';

const int _pan139PageSize = 100;
const Duration _pan139Timeout = Duration(seconds: 20);

class Pan139AuthInfo {
  const Pan139AuthInfo({
    required this.rawBase64,
    required this.platform,
    required this.account,
    required this.tokenPart,
    required this.expirationMs,
  });

  final String rawBase64;
  final String platform;
  final String account;
  final String tokenPart;
  final int expirationMs;
}

/// JavaScript `encodeURIComponent` compatible encoder (keeps `! ' ( ) *`, encodes space as `%20`).
String pan139EncodeUriComponent(String value) {
  return Uri.encodeComponent(
    value,
  ).replaceAll('%21', '!').replaceAll('%27', "'").replaceAll('%28', '(').replaceAll('%29', ')').replaceAll('%2A', '*');
}

/// Computes `Mcloud-Sign` digest: uppercase MD5(md5(b64(sorted(encodeURIComponent(body)))) + md5("$ts:$rand")).
String pan139CalSign({required String bodyJson, required String timestamp, required String randStr}) {
  final encoded = pan139EncodeUriComponent(bodyJson);
  final chars = encoded.split('')..sort();
  final b64 = base64.encode(utf8.encode(chars.join()));
  final part1 = md5.convert(utf8.encode(b64)).toString();
  final part2 = md5.convert(utf8.encode('$timestamp:$randStr')).toString();
  return md5.convert(utf8.encode('$part1$part2')).toString().toUpperCase();
}

/// Parses a `Basic <base64>` (or bare `<base64>`) Authorization token for 中国移动云盘.
Pan139AuthInfo pan139ParseAuthorization(String raw) {
  var cleaned = raw.trim();
  if (cleaned.toLowerCase().startsWith('basic ')) {
    cleaned = cleaned.substring(6).trim();
  }
  if (cleaned.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权凭据为空');
  }
  final String decoded;
  try {
    decoded = utf8.decode(base64.decode(base64.normalize(cleaned)));
  } catch (_) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权凭据格式无效');
  }
  final parts = decoded.split(':');
  if (parts.length < 3) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权凭据缺少必要字段');
  }
  final platform = parts[0].trim();
  final account = parts[1].trim();
  final tokenPart = parts.sublist(2).join(':').trim();
  final tokenSegments = tokenPart.split('|');
  if (platform.isEmpty || account.isEmpty || tokenSegments.length < 4) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘令牌格式不完整');
  }
  final expirationMs = int.tryParse(tokenSegments[3].trim());
  if (expirationMs == null || expirationMs <= 0) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘令牌有效期格式无效');
  }
  return Pan139AuthInfo(
    rawBase64: cleaned,
    platform: platform,
    account: account,
    tokenPart: tokenPart,
    expirationMs: expirationMs,
  );
}

/// Formats local/China timestamp `YYYY-MM-DD HH:mm:ss` and computes `Mcloud-Sign` headers for `personal_new`.
Map<String, String> pan139BuildHeaders({
  required String authorizationBase64,
  required String bodyJson,
  DateTime? now,
  String? randStr,
}) {
  final current = now ?? clock.now();
  final rand = randStr ?? _randomAlnum(16);
  final ts =
      '${current.year.toString().padLeft(4, '0')}-'
      '${current.month.toString().padLeft(2, '0')}-'
      '${current.day.toString().padLeft(2, '0')} '
      '${current.hour.toString().padLeft(2, '0')}:'
      '${current.minute.toString().padLeft(2, '0')}:'
      '${current.second.toString().padLeft(2, '0')}';
  final sign = pan139CalSign(bodyJson: bodyJson, timestamp: ts, randStr: rand);
  return {
    'Accept': 'application/json, text/plain, */*',
    'Content-Type': 'application/json',
    'Authorization': 'Basic $authorizationBase64',
    'Caller': 'web',
    'Cms-Device': 'default',
    'Mcloud-Channel': '1000101',
    'Mcloud-Client': '10701',
    'Mcloud-Route': '001',
    'Mcloud-Sign': '$ts,$rand,$sign',
    'Mcloud-Version': '7.14.0',
    'Origin': 'https://yun.139.com',
    'Referer': 'https://yun.139.com/w/',
    'x-DeviceInfo': '||9|7.14.0|chrome|120.0.0.0|||windows 10||zh-CN|||',
    'x-huawei-channelSrc': '10000034',
    'x-inner-ntwk': '2',
    'x-m4c-caller': 'PC',
    'x-m4c-src': '10002',
    'x-SvcType': '1',
    'X-Yun-Api-Version': 'v1',
    'X-Yun-App-Channel': '10000034',
    'X-Yun-Channel-Source': '10000034',
    'X-Yun-Client-Info': '||9|7.14.0|chrome|120.0.0.0|||windows 10||zh-CN|||dW5kZWZpbmVk||',
    'X-Yun-Module-Type': '100',
    'X-Yun-Svc-Type': '1',
  };
}

/// JS capture script injected into WebView for 中国移动云盘 login (`https://yun.139.com/w/`).
String buildPan139CaptureScript({required bool isDesktop}) {
  final postExpr = isDesktop
      ? "if (window.desktopWebview && typeof window.desktopWebview.postMessage === 'function') { window.desktopWebview.postMessage('direct_auth_captured', serialized); }"
      : "if (window.TtplayDirectAuth && typeof window.TtplayDirectAuth.postMessage === 'function') { window.TtplayDirectAuth.postMessage(serialized); }";

  return '''
(() => {
  if (window.__ttplay139Hooked) return;
  window.__ttplay139Hooked = true;
  let reported = false;

  const readCookie = (key) => {
    try {
      const m = document.cookie.match(new RegExp('(?:^|;\\\\s*)' + key + '=([^;]*)'));
      return m ? decodeURIComponent(m[1]) : '';
    } catch (_) {
      return '';
    }
  };

  const isValid139Auth = (raw) => {
    if (!raw || typeof raw !== 'string') return '';
    const trimmed = raw.trim();
    const b64 = trimmed.toLowerCase().startsWith('basic ') ? trimmed.slice(6).trim() : trimmed;
    if (!b64 || b64.length < 16) return '';
    try {
      const decoded = atob(b64);
      const splits = decoded.split(':');
      if (splits.length < 3 || !splits[1] || !splits[2].includes('|')) return '';
      return b64;
    } catch (_) {
      return '';
    }
  };

  const tryEmit = (rawAuth) => {
    if (reported) return;
    const b64 = isValid139Auth(rawAuth);
    if (!b64) return;
    reported = true;
    try {
      const payload = {
        authorization: b64,
        user_domain_id: readCookie('ud_id') || ''
      };
      const serialized = JSON.stringify(payload);
      $postExpr
    } catch (_) {}
  };

  const checkHeaderPair = (name, value) => {
    if (!name || typeof value !== 'string') return;
    if (String(name).toLowerCase() === 'authorization') {
      tryEmit(value);
    }
  };

  const origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
  XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
    checkHeaderPair(name, value);
    return origSetHeader.apply(this, arguments);
  };

  const origFetch = window.fetch;
  if (typeof origFetch === 'function') {
    window.fetch = function(input, init) {
      const hdrs = init && init.headers;
      if (hdrs) {
        if (typeof hdrs.forEach === 'function') {
          hdrs.forEach((v, k) => checkHeaderPair(k, v));
        } else if (Array.isArray(hdrs)) {
          for (const pair of hdrs) {
            if (Array.isArray(pair) && pair.length >= 2) checkHeaderPair(pair[0], pair[1]);
          }
        } else if (typeof hdrs === 'object') {
          for (const [k, v] of Object.entries(hdrs)) checkHeaderPair(k, v);
        }
      }
      return origFetch.apply(this, arguments);
    };
  }

  const scanStorageAndCookies = () => {
    if (reported) return;
    const cookieAuth = readCookie('authorization') || readCookie('Authorization');
    if (cookieAuth) tryEmit(cookieAuth);
    try {
      for (let i = 0; i < localStorage.length; i++) {
        const k = localStorage.key(i);
        if (!k) continue;
        const val = localStorage.getItem(k);
        if (val && (k.toLowerCase().includes('auth') || k.toLowerCase().includes('token'))) {
          tryEmit(val);
        }
      }
    } catch (_) {}
  };
  setInterval(scanStorageAndCookies, 900);
})();
''';
}

/// Validates captured `Authorization` against `qryRoutePolicy` and builds a mount grant.
Future<OAuthDriveGrant> buildPan139GrantFromCapture({
  required http.Client httpClient,
  required Map<String, dynamic> raw,
  DateTime? now,
}) async {
  final current = now ?? clock.now();
  final authRaw = _str(raw['authorization']);
  final info = pan139ParseAuthorization(authRaw);
  final userDomainId = _str(raw['user_domain_id']);

  final routeHost = await pan139QueryRoutePolicy(
    httpClient: httpClient,
    authorizationBase64: info.rawBase64,
    account: info.account,
    now: current,
  );
  final nowUnix = current.millisecondsSinceEpoch ~/ 1000;

  return OAuthDriveGrant(
    provider: '139',
    subject: info.account,
    label: _maskPhone(info.account),
    accessToken: info.rawBase64,
    refreshToken: info.rawBase64,
    expiresAt: info.expirationMs ~/ 1000,
    issuedAt: nowUnix,
    apiHost: routeHost,
    userDomainId: userDomainId,
    tokenSource: OAuthDriveGrant.tokenSourceDirect,
  );
}

/// Refreshes a 中国移动云盘 Authorization token via XML `authTokenRefresh.do` (no password needed).
Future<OAuthDriveGrant> pan139RefreshGrant({
  required http.Client httpClient,
  required OAuthDriveGrant stale,
  DateTime? now,
}) async {
  final current = now ?? clock.now();
  final info = pan139ParseAuthorization(stale.accessToken);
  if (info.expirationMs <= current.millisecondsSinceEpoch) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权已过期，请重新登录');
  }

  final xmlBody =
      '<root><token>${_escapeXml(info.tokenPart)}</token>'
      '<account>${_escapeXml(info.account)}</account>'
      '<clienttype>656</clienttype></root>';
  final resp = await _sendRaw(
    httpClient,
    'POST',
    Uri.parse(pan139RefreshTokenUrl),
    headers: const {'Content-Type': 'application/xml', 'Accept': 'application/xml,text/xml,*/*'},
    body: xmlBody,
  );
  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权已失效，请重新登录');
  }
  final xmlText = utf8.decode(resp.bodyBytes, allowMalformed: true);
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xmlText);
  } catch (_) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘刷新返回无法解析，请重新登录');
  }

  final returnCode = doc.rootElement.getElement('return')?.innerText.trim() ?? '';
  final newToken = doc.rootElement.getElement('token')?.innerText.trim() ?? '';
  final desc = doc.rootElement.getElement('desc')?.innerText.trim() ?? '';
  if (returnCode != '0' || newToken.isEmpty) {
    throw StorageException(
      StorageErrorKind.unauthorized,
      desc.isNotEmpty ? '中国移动云盘刷新令牌失效 ($desc)，请重新登录' : '中国移动云盘刷新令牌失效，请重新登录',
    );
  }

  final nextBase64 = base64.encode(utf8.encode('${info.platform}:${info.account}:$newToken'));
  final nextInfo = pan139ParseAuthorization(nextBase64);
  final nowUnix = current.millisecondsSinceEpoch ~/ 1000;
  return stale.copyWith(
    accessToken: nextBase64,
    refreshToken: nextBase64,
    expiresAt: nextInfo.expirationMs ~/ 1000,
    issuedAt: nowUnix,
  );
}

/// Queries personal cloud host from `qryRoutePolicy`.
Future<String> pan139QueryRoutePolicy({
  required http.Client httpClient,
  required String authorizationBase64,
  required String account,
  DateTime? now,
}) async {
  final bodyJson = jsonEncode({
    'userInfo': {'userType': 1, 'accountType': 1, 'accountName': account},
    'modAddrType': 1,
  });
  final resp = await _sendRaw(
    httpClient,
    'POST',
    Uri.parse(pan139RoutePolicyUrl),
    headers: pan139BuildHeaders(authorizationBase64: authorizationBase64, bodyJson: bodyJson, now: now),
    body: bodyJson,
  );
  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权已失效');
  }
  final map = _decodeJsonMap(resp, '获取中国移动云盘节点路由失败');
  _throwIf139Error(map);
  final list = _asList(_asMap(map['data'])?['routePolicyList']) ?? const <dynamic>[];
  for (final item in list) {
    final m = _asMap(item);
    if (m == null) continue;
    if (_str(m['modName']) == 'personal') {
      final host = _str(m['httpsUrl']).replaceFirst(RegExp(r'/+$'), '');
      if (host.isNotEmpty) return host;
    }
  }
  throw const StorageException(StorageErrorKind.other, '中国移动云盘未返回个人云服务地址');
}

Future<DirectDrivePage> pan139ListPage({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String personalHost,
  required String parentFileId,
  String? cursor,
  DateTime? now,
}) async {
  final effectiveParentId = parentFileId.isEmpty ? pan139RootFolderId : parentFileId;
  final bodyJson = jsonEncode({
    'imageThumbnailStyleList': const ['Small', 'Large'],
    'orderBy': 'updated_at',
    'orderDirection': 'DESC',
    'pageInfo': {'pageCursor': cursor ?? '', 'pageSize': _pan139PageSize},
    'parentFileId': effectiveParentId,
  });
  final resp = await _sendRaw(
    httpClient,
    'POST',
    Uri.parse('$personalHost/file/list'),
    headers: pan139BuildHeaders(authorizationBase64: grant.accessToken, bodyJson: bodyJson, now: now),
    body: bodyJson,
  );
  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权已失效');
  }
  final map = _decodeJsonMap(resp, '读取中国移动云盘目录失败');
  _throwIf139Error(map);

  final data = _asMap(map['data']) ?? const <String, dynamic>{};
  final rawItems = _asList(data['items']) ?? const <dynamic>[];
  final nextCursor = _str(data['nextPageCursor']);

  final items = <DirectDriveItem>[];
  for (final raw in rawItems) {
    final f = _asMap(raw);
    if (f == null) continue;
    final id = _str(f['fileId']);
    final name = _str(f['name']);
    if (id.isEmpty || name.isEmpty || name == '.' || name == '..' || name.contains('/') || name.contains('\\')) {
      continue;
    }
    final isDir = _str(f['type']) == 'folder';
    items.add((
      id: id,
      name: name,
      isDirectory: isDir,
      size: isDir ? null : _intOrNull(f['size']),
      modifiedAt: _parseIsoTime(f['updatedAt']),
      createdAt: _parseIsoTime(f['createdAt']),
    ));
  }
  return (items: items, nextCursor: nextCursor.isEmpty ? null : nextCursor);
}

Future<StorageLink> pan139ResolveLink({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String personalHost,
  required String fileId,
  DateTime? now,
}) async {
  final bodyJson = jsonEncode({'fileId': fileId});
  final resp = await _sendRaw(
    httpClient,
    'POST',
    Uri.parse('$personalHost/file/getDownloadUrl'),
    headers: pan139BuildHeaders(authorizationBase64: grant.accessToken, bodyJson: bodyJson, now: now),
    body: bodyJson,
  );
  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权已失效');
  }
  final map = _decodeJsonMap(resp, '获取中国移动云盘下载地址失败');
  _throwIf139Error(map);

  final data = _asMap(map['data']) ?? const <String, dynamic>{};
  final cdnSwitch = data['cdnSwitch'] == true;
  final cdnUrl = _str(data['cdnUrl']);
  final rawUrl = (cdnSwitch && cdnUrl.isNotEmpty) ? cdnUrl : _str(data['url']);
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || uri.host.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '中国移动云盘未返回有效的下载地址');
  }
  return StorageLink(uri);
}

Future<DriveAccountSnapshot> pan139ProbeAccount({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String personalHost,
  DateTime? now,
}) async {
  if (grant.userDomainId.isNotEmpty) {
    try {
      final bodyJson = jsonEncode({'userDomainId': grant.userDomainId});
      final resp = await _sendRaw(
        httpClient,
        'POST',
        Uri.parse(pan139QuotaDetailUrl),
        headers: pan139BuildHeaders(authorizationBase64: grant.accessToken, bodyJson: bodyJson, now: now),
        body: bodyJson,
      );
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        throw const StorageException(StorageErrorKind.unauthorized, '中国移动云盘授权已失效');
      }
      final map = _decodeJsonMap(resp, '');
      _throwIf139Error(map);
      final data = _asMap(map['data']) ?? const <String, dynamic>{};
      final total = _posIntOrNull(data['diskSize']);
      final free = _nonNegIntOrNull(data['freeDiskSize']);
      if (total != null && free != null) {
        final used = (total - free).clamp(0, total);
        return DriveAccountSnapshot(usedBytes: used, totalBytes: total);
      }
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) rethrow;
    }
  }
  await pan139ListPage(
    httpClient: httpClient,
    grant: grant,
    personalHost: personalHost,
    parentFileId: pan139RootFolderId,
    now: now,
  );
  return const DriveAccountSnapshot();
}

void _throwIf139Error(Map<String, dynamic> map) {
  final success = map['success'];
  if (success == true) return;
  final code = _str(map['code']);
  final message = _str(map['message']);
  final combined = '$code $message'.toLowerCase();
  if (code == '401' ||
      combined.contains('token') ||
      combined.contains('auth') ||
      combined.contains('unauthorized') ||
      message.contains('登录') ||
      message.contains('失效') ||
      message.contains('过期')) {
    throw StorageException(StorageErrorKind.unauthorized, message.isNotEmpty ? message : '中国移动云盘授权已失效');
  }
  throw StorageException(StorageErrorKind.other, message.isNotEmpty ? message : '中国移动云盘未能完成请求');
}

String _maskPhone(String raw) {
  final trimmed = raw.trim();
  if (RegExp(r'^\d{11}$').hasMatch(trimmed)) {
    return '${trimmed.substring(0, 3)}****${trimmed.substring(7)}';
  }
  return trimmed;
}

String _escapeXml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

String _randomAlnum(int length) {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final rng = Random();
  return String.fromCharCodes(Iterable.generate(length, (_) => chars.codeUnitAt(rng.nextInt(chars.length))));
}

DateTime? _parseIsoTime(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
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
    final streamed = await client.send(req).timeout(_pan139Timeout);
    return await http.Response.fromStream(streamed).timeout(_pan139Timeout);
  } on TimeoutException {
    throw const StorageException(StorageErrorKind.network, '中国移动云盘请求超时，请检查网络连接');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接中国移动云盘服务器: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '中国移动云盘网络请求失败: ${e.message}');
  }
}

Map<String, dynamic> _decodeJsonMap(http.Response resp, String errorMessage) {
  try {
    final decoded = jsonDecode(utf8.decode(resp.bodyBytes, allowMalformed: true));
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
  } catch (_) {}
  throw StorageException(StorageErrorKind.other, errorMessage.isNotEmpty ? errorMessage : '中国移动云盘返回了无法解析的数据');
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
