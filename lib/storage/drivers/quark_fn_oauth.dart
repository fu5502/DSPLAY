import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../oauth_drive_provider.dart';
import '../storage_driver.dart';
import 'oauth_drive_grant.dart';

const String quarkFnOAuthBase = 'https://oauth.fnnas.com/api/v1/oauth';
const String quarkFnCallbackUrl = 'https://dsplay.local/oauth/quark-fn/callback';
const String _quarkUserInfoEndpoint = 'https://open-api-drive.quark.cn/open/v1/user/info';
const Duration _quarkFnTimeout = Duration(seconds: 20);
const Uuid _quarkFnUuid = Uuid();

/// Extracts `nonce` and `error` when [rawUrl] matches [callbackUrl].
({String? nonce, String? error})? tryParseQuarkFnCallbackUrl(String rawUrl, {String callbackUrl = quarkFnCallbackUrl}) {
  final uri = Uri.tryParse(rawUrl);
  final expected = Uri.tryParse(callbackUrl);
  if (uri == null || expected == null) return null;
  if (uri.scheme.toLowerCase() != expected.scheme.toLowerCase()) return null;
  if (uri.host.toLowerCase() != expected.host.toLowerCase()) return null;
  if (_effectivePort(uri) != _effectivePort(expected)) return null;
  if (uri.path != expected.path) return null;
  final nonce = uri.queryParameters['nonce']?.trim();
  final error = uri.queryParameters['error']?.trim();
  return (nonce: nonce, error: error);
}

int _effectivePort(Uri uri) {
  if (uri.hasPort) return uri.port;
  return switch (uri.scheme.toLowerCase()) {
    'https' => 443,
    'http' => 80,
    _ => -1,
  };
}

/// Requests a Quark FN OAuth authorization URL from Feiniu's public OAuth gateway.
Future<Uri> fetchQuarkFnAuthUrl({
  required http.Client httpClient,
  String fnApp = OAuthDriveGrant.defaultFnApp,
  String callbackUrl = quarkFnCallbackUrl,
}) async {
  final map = await _sendJson(
    httpClient: httpClient,
    method: 'POST',
    uri: Uri.parse('$quarkFnOAuthBase/getAuthUrl'),
    headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
    body: jsonEncode({
      'authType': 4,
      'grantType': 'authorization_code',
      'redirectUrlToFrontend': callbackUrl,
      'trimAppId': fnApp,
    }),
    timeoutMessage: '获取夸克 · 飞牛 FN 授权链接超时，请重试',
    networkPrefix: '无法连接飞牛 FN 授权服务',
    parseErrorMessage: '飞牛 FN 授权服务返回了无法解析的响应',
  );

  if (_int(map['code']) != 0) {
    final msg = _str(map['msg']).trim();
    throw StorageException(StorageErrorKind.other, msg.isNotEmpty ? msg : '获取夸克 · 飞牛 FN 授权链接失败');
  }
  final data = _asMap(map['data']);
  final rawLink = _str(data?['authUrlWithNonce']).trim();
  final uri = Uri.tryParse(rawLink);
  if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.toLowerCase() != 'pan.quark.cn') {
    throw const StorageException(StorageErrorKind.other, '飞牛 FN 返回的夸克授权链接无效');
  }
  return uri;
}

/// Exchanges [nonce] for Quark FN tokens + signing credentials, fetches Quark user
/// identity, and returns a complete [OAuthDriveGrant].
Future<OAuthDriveGrant> exchangeQuarkFnNonceAndBuildGrant({
  required http.Client httpClient,
  required String nonce,
  String fnApp = OAuthDriveGrant.defaultFnApp,
  DateTime? now,
}) async {
  final cleanedNonce = nonce.trim();
  if (cleanedNonce.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '飞牛未返回授权凭证，请重试');
  }

  final exchangeMap = await _sendJson(
    httpClient: httpClient,
    method: 'POST',
    uri: Uri.parse('$quarkFnOAuthBase/exchangeToken'),
    headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
    body: jsonEncode({'authType': 4, 'nonce': cleanedNonce, 'trimAppId': fnApp}),
    timeoutMessage: '交换夸克 · 飞牛 FN 授权凭证超时，请重试',
    networkPrefix: '无法连接飞牛 FN 授权服务',
    parseErrorMessage: '飞牛 FN 授权服务返回了无法解析的令牌响应',
  );

  if (_int(exchangeMap['code']) != 0) {
    final msg = _str(exchangeMap['msg']).trim();
    throw StorageException(StorageErrorKind.unauthorized, msg.isNotEmpty ? msg : '夸克 · 飞牛 FN 授权换取失败，请重试');
  }

  final data = _asMap(exchangeMap['data']) ?? const <String, dynamic>{};
  final accessToken = _str(data['accessToken']).trim();
  final refreshToken = _str(data['refreshToken']).trim();
  final appId = _str(data['appId']).trim();
  final signKey = _str(data['signKey']).trim();
  final expiresIn = _int(data['expiresIn']);

  if (accessToken.isEmpty || appId.isEmpty || signKey.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '夸克 · 飞牛 FN 授权结果缺少访问令牌或签名凭据');
  }

  final current = now ?? clock.now();
  final ts = current.millisecondsSinceEpoch.toString();
  final sig = sha256.convert(utf8.encode('GET&/open/v1/user/info&$ts&$signKey')).toString();
  final userUri = Uri.parse(
    _quarkUserInfoEndpoint,
  ).replace(queryParameters: {'req_id': _quarkFnUuid.v4(), 'access_token': accessToken});

  final userMap = await _sendJson(
    httpClient: httpClient,
    method: 'GET',
    uri: userUri,
    headers: {'Accept': 'application/json', 'x-pan-tm': ts, 'x-pan-token': sig, 'x-pan-client-id': appId},
    timeoutMessage: '获取夸克账号信息超时，请重试',
    networkPrefix: '无法连接夸克开放平台',
    parseErrorMessage: '夸克开放平台返回了无法解析的账号信息',
  );

  final errno = _str(userMap['errno']).trim();
  final status = userMap['status'];
  if ((errno.isNotEmpty && errno != '0') || (status != null && _int(status) < 0)) {
    throw const StorageException(StorageErrorKind.unauthorized, '夸克授权凭据无效，请重新授权');
  }

  final userData = _asMap(userMap['data']) ?? const <String, dynamic>{};
  final subject = _str(userData['user_id']).trim();
  if (subject.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '未能获取夸克账号标识');
  }
  final nickname = _str(userData['nickname']).trim();
  final label = nickname.isNotEmpty ? nickname : subject;

  final nowUnix = current.millisecondsSinceEpoch ~/ 1000;
  final expiresAt = expiresIn > 0 ? nowUnix + expiresIn : 0;
  final issuedAt = expiresIn > 0 ? nowUnix : 0;

  return OAuthDriveGrant(
    provider: OAuthDriveProvider.quarkFn.id,
    subject: subject,
    label: label,
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: expiresAt,
    issuedAt: issuedAt,
    fnClientId: appId,
    fnSignKey: signKey,
    fnApp: fnApp,
  );
}

Future<Map<String, dynamic>> _sendJson({
  required http.Client httpClient,
  required String method,
  required Uri uri,
  required Map<String, String> headers,
  String? body,
  required String timeoutMessage,
  required String networkPrefix,
  required String parseErrorMessage,
}) async {
  final http.Response resp;
  try {
    resp = switch (method) {
      'POST' => await httpClient.post(uri, headers: headers, body: body).timeout(_quarkFnTimeout),
      _ => await httpClient.get(uri, headers: headers).timeout(_quarkFnTimeout),
    };
  } on TimeoutException {
    throw StorageException(StorageErrorKind.network, timeoutMessage);
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '$networkPrefix: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '$networkPrefix: ${e.message}');
  }

  if (resp.statusCode == 401 || resp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '夸克 · 飞牛 FN 授权已失效，请重新授权');
  }
  if (resp.statusCode == 429) {
    throw const StorageException(StorageErrorKind.rateLimited, '请求过于频繁，请稍后重试');
  }

  final dynamic decoded;
  try {
    decoded = jsonDecode(utf8.decode(resp.bodyBytes));
  } catch (_) {
    throw StorageException(StorageErrorKind.other, parseErrorMessage);
  }
  if (resp.statusCode ~/ 100 != 2 || decoded is! Map) {
    throw StorageException(StorageErrorKind.other, parseErrorMessage);
  }
  return decoded.cast<String, dynamic>();
}

Map<String, dynamic>? _asMap(Object? value) =>
    value is Map<String, dynamic> ? value : (value is Map ? value.cast<String, dynamic>() : null);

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
