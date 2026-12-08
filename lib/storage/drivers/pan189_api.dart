import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../http_range_reader.dart';
import '../storage_driver.dart';
import 'oauth_drive_grant.dart';

const String pan189AppId = '9317140619';
const String pan189AccountType = '02';
const String pan189LoginClientType = '10020';
const String pan189QrClientType = '1';
const String pan189PcClientType = 'TELEPC';
const String pan189Version = '7.2.4.0';
const String pan189ChannelId = 'web_cloud.189.cn';
const String pan189WebUrl = 'https://cloud.189.cn';
const String pan189AuthUrl = 'https://open.e.189.cn';
const String pan189ApiUrl = 'https://api.cloud.189.cn';
const String pan189ReturnUrl = 'https://m.cloud.189.cn/zhuanti/2020/loginErrorPc/index.html';
const String pan189RootFolderId = '-11';
const String pan189UserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

const int _pan189PageSize = 1000;
const Duration _pan189Timeout = Duration(seconds: 20);
const Uuid _pan189Uuid = Uuid();

typedef DirectDriveItem = ({
  String id,
  String name,
  bool isDirectory,
  int? size,
  DateTime? modifiedAt,
  DateTime? createdAt,
});

typedef DirectDrivePage = ({List<DirectDriveItem> items, String? nextCursor});

/// Computes the uppercase hex HMAC-SHA1 signature required by 天翼云盘 PC API.
String pan189SignHmac({
  required String sessionSecret,
  required String sessionKey,
  required String method,
  required String requestPath,
  required String dateGmt,
  String params = '',
}) {
  final buffer = StringBuffer('SessionKey=$sessionKey&Operate=$method&RequestURI=$requestPath&Date=$dateGmt');
  if (params.isNotEmpty) {
    buffer.write('&params=$params');
  }
  final hmac = Hmac(sha1, utf8.encode(sessionSecret));
  final digest = hmac.convert(utf8.encode(buffer.toString()));
  return digest.toString().toUpperCase();
}

/// Formats [utc] as RFC 1123 HTTP GMT date string for `Date` signature headers.
String pan189FormatHttpDate(DateTime utc) => HttpDate.format(utc.toUtc());

/// Formats [local] into `YYYY-MM-DDHH:mm:ss.SSS` required by `qrcodeLoginState.do`.
String pan189FormatQrDate(DateTime local) {
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  final ss = local.second.toString().padLeft(2, '0');
  final ms = local.millisecond.toString().padLeft(3, '0');
  return '$y-$m-$d$hh:$mm:$ss.$ms';
}

/// Returns standard PC suffix query parameters attached to `api.cloud.189.cn` calls.
Map<String, String> pan189ClientSuffix({Random? random}) {
  final rng = random ?? Random();
  final n1 = rng.nextInt(100000);
  final n2 = rng.nextInt(1000000000);
  return {
    'clientType': pan189PcClientType,
    'version': pan189Version,
    'channelId': pan189ChannelId,
    'rand': '${n1}_$n2',
  };
}

/// Restores escaped single quotes occasionally returned by 天翼云盘 filenames.
String pan189NormalizeName(String name) => name.replaceAll(r"\'", "'");

/// Parses timestamps returned by `listFiles.action` (UTC+8 when offset omitted).
DateTime? pan189ParseTimestamp(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().trim().replaceAll('\u202f', ' ').replaceAll('\u00a0', ' ');
  if (text.isEmpty) return null;

  final numeric = int.tryParse(text);
  if (numeric != null && numeric > 0) {
    final ms = numeric < 100000000000 ? numeric * 1000 : numeric;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  final isoMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})$').firstMatch(text);
  if (isoMatch != null) {
    final year = int.parse(isoMatch.group(1)!);
    final month = int.parse(isoMatch.group(2)!);
    final day = int.parse(isoMatch.group(3)!);
    final hour = int.parse(isoMatch.group(4)!);
    final minute = int.parse(isoMatch.group(5)!);
    final second = int.parse(isoMatch.group(6)!);
    return DateTime.utc(year, month, day, hour - 8, minute, second);
  }

  const months = <String, int>{
    'Jan': 1,
    'Feb': 2,
    'Mar': 3,
    'Apr': 4,
    'May': 5,
    'Jun': 6,
    'Jul': 7,
    'Aug': 8,
    'Sep': 9,
    'Oct': 10,
    'Nov': 11,
    'Dec': 12,
  };
  final enMatch = RegExp(
    r'^([A-Za-z]{3})\s+(\d{1,2}),?\s+(\d{4}),?\s+(\d{1,2}):(\d{2}):(\d{2})\s+(AM|PM)(?:\s*([+-]\d{2})(?::?(\d{2}))?)?$',
  ).firstMatch(text);
  if (enMatch != null) {
    final month = months[enMatch.group(1)!];
    if (month != null) {
      final day = int.parse(enMatch.group(2)!);
      final year = int.parse(enMatch.group(3)!);
      var hour = int.parse(enMatch.group(4)!);
      final minute = int.parse(enMatch.group(5)!);
      final second = int.parse(enMatch.group(6)!);
      final ampm = enMatch.group(7)!;
      if (ampm == 'PM' && hour < 12) hour += 12;
      if (ampm == 'AM' && hour == 12) hour = 0;
      final tzHour = int.tryParse(enMatch.group(8) ?? '+08') ?? 8;
      final tzMin = int.tryParse(enMatch.group(9) ?? '0') ?? 0;
      final offsetMinutes = tzHour >= 0 ? tzHour * 60 + tzMin : tzHour * 60 - tzMin;
      return DateTime.utc(year, month, day, hour, minute, second).subtract(Duration(minutes: offsetMinutes));
    }
  }

  return DateTime.tryParse(text);
}

class Pan189QrTicket {
  const Pan189QrTicket({
    required this.uuid,
    required this.encryUuid,
    required this.paramId,
    required this.lt,
    required this.reqId,
    required this.referer,
    required this.userFinger,
  });

  final String uuid;
  final String encryUuid;
  final String paramId;
  final String lt;
  final String reqId;
  final String referer;
  final String userFinger;
}

enum Pan189QrStatus { pending, scanned, expired, authenticated }

class Pan189QrPollResult {
  const Pan189QrPollResult._(this.status, {this.grant});

  const Pan189QrPollResult.pending() : this._(Pan189QrStatus.pending);
  const Pan189QrPollResult.scanned() : this._(Pan189QrStatus.scanned);
  const Pan189QrPollResult.expired() : this._(Pan189QrStatus.expired);
  const Pan189QrPollResult.authenticated(OAuthDriveGrant grant) : this._(Pan189QrStatus.authenticated, grant: grant);

  final Pan189QrStatus status;
  final OAuthDriveGrant? grant;
}

/// QR code authenticator for 天翼云盘 PC desktop mounting (`open.e.189.cn` -> `api.cloud.189.cn`).
class Pan189QrLogin {
  Pan189QrLogin({http.Client? httpClient, DateTime Function()? now, Random? random})
    : _http = httpClient ?? http.Client(),
      _ownsHttp = httpClient == null,
      _now = now ?? clock.now,
      _random = random ?? Random();

  final http.Client _http;
  final bool _ownsHttp;
  final DateTime Function() _now;
  final Random _random;
  final Map<String, String> _cookies = {};

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  Future<Pan189QrTicket> start() async {
    _cookies.clear();
    final finger = (1000000000 + _random.nextInt(900000000) + _random.nextInt(100000000)).toString();
    final startUri = Uri.parse('$pan189WebUrl/api/portal/unifyLoginForPC.action').replace(
      queryParameters: {
        'appId': pan189AppId,
        'clientType': pan189LoginClientType,
        'returnURL': pan189ReturnUrl,
        'timeStamp': _now().toUtc().millisecondsSinceEpoch.toString(),
      },
    );

    final (:response, :finalUri) = await _getWithRedirects(startUri);
    var lt = finalUri.queryParameters['lt'] ?? '';
    var reqId = finalUri.queryParameters['reqId'] ?? '';
    var paramId = '';
    var referer = finalUri.toString();

    if (lt.isEmpty || reqId.isEmpty) {
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      lt = _matchRegex(body, r'lt\s*=\s*"(.+?)"') ?? '';
      reqId = _matchRegex(body, r'reqId\s*=\s*"(.+?)"') ?? '';
      paramId = _matchRegex(body, r'paramId\s*=\s*"(.+?)"') ?? '';
      if (lt.isEmpty || reqId.isEmpty || paramId.isEmpty) {
        throw const StorageException(StorageErrorKind.other, '无法获取天翼云盘登录初始化参数');
      }
      final encryptUrl = _matchRegex(body, r'encryptUrl\s*=\s*"(.+?)"') ?? '';
      final refererQuery = <String, String>{'appId': pan189AppId, 'lt': lt, 'reqId': reqId};
      if (encryptUrl.isNotEmpty) {
        refererQuery['encryptUrl'] = encryptUrl;
      }
      referer = Uri.parse(
        '$pan189AuthUrl/api/logbox/separate/web/index.html',
      ).replace(queryParameters: refererQuery).toString();
    }

    final loginHeaders = <String, String>{
      'REQID': reqId,
      'lt': lt,
      'user-finger': finger,
      'Referer': referer.isNotEmpty ? referer : pan189AuthUrl,
    };

    if (paramId.isEmpty) {
      final appConfResp = await _sendForm(
        Uri.parse('$pan189AuthUrl/api/logbox/oauth2/appConf.do'),
        headers: loginHeaders,
        form: const {'version': '2.0', 'appKey': pan189AppId},
      );
      final appConf = _decodeJsonMap(appConfResp, '获取天翼云盘应用配置失败');
      final resultCode = appConf['result'];
      final ok = resultCode == null || resultCode == 0 || resultCode == '0' || resultCode == '';
      paramId = _str(_asMap(appConf['data'])?['paramId']);
      if (!ok || paramId.isEmpty) {
        final msg = _str(appConf['msg']);
        throw StorageException(StorageErrorKind.other, msg.isNotEmpty ? '获取天翼云盘登录参数失败: $msg' : '获取天翼云盘登录参数失败');
      }
    }

    final uuidResp = await _sendForm(
      Uri.parse('$pan189AuthUrl/api/logbox/oauth2/getUUID.do'),
      headers: loginHeaders,
      form: const {'appId': pan189AppId},
    );
    final uuidJson = _decodeJsonMap(uuidResp, '获取天翼云盘登录二维码失败');
    final uuid = _str(uuidJson['uuid']);
    final encryUuid = _str(uuidJson['encryuuid']);
    if (uuid.isEmpty) {
      throw const StorageException(StorageErrorKind.other, '天翼云盘未返回有效的二维码标识');
    }

    return Pan189QrTicket(
      uuid: uuid,
      encryUuid: encryUuid,
      paramId: paramId,
      lt: lt,
      reqId: reqId,
      referer: referer,
      userFinger: finger,
    );
  }

  Future<Pan189QrPollResult> poll(Pan189QrTicket ticket) async {
    final now = _now();
    final resp = await _sendForm(
      Uri.parse('$pan189AuthUrl/api/logbox/oauth2/qrcodeLoginState.do'),
      headers: {
        'REQID': ticket.reqId,
        'lt': ticket.lt,
        'user-finger': ticket.userFinger,
        'Referer': ticket.referer.isNotEmpty ? ticket.referer : pan189AuthUrl,
      },
      form: {
        'appId': pan189AppId,
        'clientType': pan189QrClientType,
        'returnUrl': pan189ReturnUrl,
        'paramId': ticket.paramId,
        'uuid': ticket.uuid,
        'encryuuid': ticket.encryUuid,
        'cb_SaveName': '3',
        'isOauth2': 'false',
        'state': '',
        'date': pan189FormatQrDate(now),
        'timeStamp': now.toUtc().millisecondsSinceEpoch.toString(),
      },
    );

    final state = _decodeJsonMap(resp, '查询天翼云盘扫码状态失败');
    final status = _intOrNull(state['status']) ?? -999;
    switch (status) {
      case 0:
        final redirectUrl = _str(state['redirectUrl']);
        if (redirectUrl.isEmpty) {
          throw const StorageException(StorageErrorKind.other, '天翼云盘扫码成功但缺少会话跳转地址');
        }
        final grant = await _exchangeRedirectForGrant(redirectUrl);
        return Pan189QrPollResult.authenticated(grant);
      case -106:
        return const Pan189QrPollResult.pending();
      case -11002:
        return const Pan189QrPollResult.scanned();
      case -11001:
        return const Pan189QrPollResult.expired();
      default:
        final msg = _str(state['msg']);
        throw StorageException(
          StorageErrorKind.other,
          msg.isNotEmpty ? '天翼云盘扫码登录失败 ($status): $msg' : '天翼云盘扫码登录失败 ($status)',
        );
    }
  }

  Future<OAuthDriveGrant> _exchangeRedirectForGrant(String redirectUrl) async {
    final sessionUri = Uri.parse('$pan189ApiUrl/getSessionForPC.action').replace(
      queryParameters: {
        ...pan189ClientSuffix(random: _random),
        'returnType': 'JSON',
        'redirectURL': redirectUrl,
      },
    );
    final req = http.Request('POST', sessionUri)
      ..headers.addAll({
        'Accept': 'application/json;charset=UTF-8',
        'Referer': pan189WebUrl,
        'X-Request-ID': _pan189Uuid.v4(),
      });
    final resp = await _sendAndCollectCookies(req);
    final map = _decodeJsonMap(resp, '换取天翼云盘会话失败');
    _throwIfErrorPayload(map);

    final accessToken = _str(map['accessToken']);
    final refreshToken = _str(map['refreshToken']);
    final sessionKey = _str(map['sessionKey']);
    final sessionSecret = _str(map['sessionSecret']);
    if (accessToken.isEmpty || sessionKey.isEmpty || sessionSecret.isEmpty) {
      throw const StorageException(StorageErrorKind.other, '天翼云盘未返回完整的会话凭据');
    }

    var account = _str(map['loginName']);
    if (account.isEmpty) {
      try {
        final sizeUri = Uri.parse(
          '$pan189ApiUrl/portal/getUserSizeInfo.action',
        ).replace(queryParameters: pan189ClientSuffix(random: _random));
        final dateGmt = pan189FormatHttpDate(_now());
        final sizeHeaders = {
          'Accept': 'application/json;charset=UTF-8',
          'Date': dateGmt,
          'SessionKey': sessionKey,
          'X-Request-ID': _pan189Uuid.v4(),
          'Signature': pan189SignHmac(
            sessionSecret: sessionSecret,
            sessionKey: sessionKey,
            method: 'GET',
            requestPath: sizeUri.path,
            dateGmt: dateGmt,
          ),
        };
        final sizeResp = await _sendRawHttp(_http, 'GET', sizeUri, headers: sizeHeaders);
        final sizeMap = _decodeJsonMap(sizeResp, '');
        account = _str(sizeMap['account']);
      } catch (_) {}
    }
    final subject = account.isNotEmpty ? account : sessionKey;
    final nowUnix = _now().millisecondsSinceEpoch ~/ 1000;
    return OAuthDriveGrant(
      provider: '189',
      subject: subject,
      label: account.isNotEmpty ? account : '天翼云盘账号',
      accessToken: accessToken,
      refreshToken: refreshToken,
      issuedAt: nowUnix,
      clientId: pan189AppId,
      sessionKey: sessionKey,
      sessionSecret: sessionSecret,
      tokenSource: OAuthDriveGrant.tokenSourceDirect,
    );
  }

  Future<({http.Response response, Uri finalUri})> _getWithRedirects(Uri startUri) async {
    var currentUri = startUri;
    for (var i = 0; i < 10; i++) {
      final req = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers['Accept'] = 'text/html,application/json;charset=UTF-8,*/*'
        ..headers['User-Agent'] = pan189UserAgent;
      final resp = await _sendAndCollectCookies(req);
      if (resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308) {
        final loc = resp.headers['location'];
        if (loc == null || loc.isEmpty) {
          return (response: resp, finalUri: currentUri);
        }
        currentUri = currentUri.resolveUri(Uri.parse(loc));
        continue;
      }
      return (response: resp, finalUri: currentUri);
    }
    throw const StorageException(StorageErrorKind.network, '天翼云盘登录重定向次数过多');
  }

  Future<http.Response> _sendForm(Uri uri, {required Map<String, String> headers, required Map<String, String> form}) {
    final req = http.Request('POST', uri)
      ..headers.addAll({'Accept': 'application/json;charset=UTF-8', 'User-Agent': pan189UserAgent, ...headers})
      ..bodyFields = form;
    return _sendAndCollectCookies(req);
  }

  Future<http.Response> _sendAndCollectCookies(http.Request req) async {
    if (_cookies.isNotEmpty) {
      req.headers['Cookie'] = _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }
    final http.StreamedResponse streamed;
    try {
      streamed = await _http.send(req).timeout(_pan189Timeout);
    } on TimeoutException {
      throw const StorageException(StorageErrorKind.network, '天翼云盘登录请求超时');
    } on SocketException catch (e) {
      throw StorageException(StorageErrorKind.network, '无法连接天翼云盘服务器: ${e.message}');
    } on http.ClientException catch (e) {
      throw StorageException(StorageErrorKind.network, '天翼云盘网络请求失败: ${e.message}');
    }
    final resp = await http.Response.fromStream(streamed).timeout(_pan189Timeout);
    final setCookie = resp.headers['set-cookie'];
    if (setCookie != null && setCookie.isNotEmpty) {
      for (final match in RegExp(r'(?:^|,\s*)([^=;,\s]+)=([^;,]*)').allMatches(setCookie)) {
        final k = match.group(1)!.trim();
        final v = match.group(2)!.trim();
        if (!_cookieAttributeNames.contains(k.toLowerCase())) {
          _cookies[k] = v;
        }
      }
    }
    return resp;
  }
}

const Set<String> _cookieAttributeNames = {'path', 'domain', 'expires', 'max-age', 'samesite'};

/// Refreshes either the `sessionKey/sessionSecret` (when `accessToken` is still valid)
/// or full OAuth `accessToken`/`refreshToken` via `refreshToken.do` + `getSessionForPC.action`.
Future<OAuthDriveGrant> pan189RefreshGrant({
  required http.Client httpClient,
  required OAuthDriveGrant stale,
  DateTime? now,
  bool forceTokenRefresh = false,
  Future<void> Function(Duration)? retryDelay,
}) async {
  final current = now ?? clock.now();
  final clientId = stale.clientId.isNotEmpty ? stale.clientId : pan189AppId;
  final delay = retryDelay ?? Future<void>.delayed;

  if (!forceTokenRefresh && stale.accessToken.isNotEmpty) {
    final sessionResp = await _getSessionByAccessToken(httpClient, accessToken: stale.accessToken);
    final bodyStr = utf8.decode(sessionResp.bodyBytes, allowMalformed: true);
    if (_is189RateLimited(sessionResp, bodyStr)) {
      throw const StorageException(StorageErrorKind.rateLimited, '天翼云盘请求过于频繁，请稍后再试');
    }
    if (sessionResp.statusCode >= 500) {
      throw StorageException(StorageErrorKind.network, '天翼云盘服务暂时不可用 (${sessionResp.statusCode})，请稍后再试');
    }
    final sessionMap = _tryDecodeJsonMap(bodyStr);
    final resCode = _str(sessionMap?['res_code']);
    if (sessionResp.statusCode ~/ 100 == 2 &&
        sessionMap != null &&
        (resCode.isEmpty || resCode == '0') &&
        _str(sessionMap['sessionKey']).isNotEmpty &&
        _str(sessionMap['sessionSecret']).isNotEmpty) {
      return stale.copyWith(
        accessToken: _str(sessionMap['accessToken']).isNotEmpty ? _str(sessionMap['accessToken']) : stale.accessToken,
        refreshToken: _str(sessionMap['refreshToken']).isNotEmpty
            ? _str(sessionMap['refreshToken'])
            : stale.refreshToken,
        sessionKey: _str(sessionMap['sessionKey']),
        sessionSecret: _str(sessionMap['sessionSecret']),
      );
    }
    if (sessionResp.statusCode != 401 &&
        resCode != 'UserInvalidOpenToken' &&
        !bodyStr.contains('UserInvalidOpenToken')) {
      throw StorageException(StorageErrorKind.unauthorized, _extractErrorMessage(sessionMap) ?? '天翼云盘会话刷新失败，请重新扫码授权');
    }
  }

  if (stale.refreshToken.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘缺少刷新令牌，请重新扫码授权');
  }

  const maxRateLimitRetries = 3;
  late http.Response refreshResp;
  late String refreshBodyStr;
  for (var attempt = 0; ; attempt++) {
    refreshResp = await _sendRawHttp(
      httpClient,
      'POST',
      Uri.parse('$pan189AuthUrl/api/oauth2/refreshToken.do'),
      headers: const {
        'Accept': 'application/json;charset=UTF-8',
        'Referer': pan189WebUrl,
        'User-Agent': pan189UserAgent,
      },
      body: {'clientId': clientId, 'refreshToken': stale.refreshToken, 'grantType': 'refresh_token', 'format': 'json'},
    );
    refreshBodyStr = utf8.decode(refreshResp.bodyBytes, allowMalformed: true);
    if (_is189RateLimited(refreshResp, refreshBodyStr)) {
      if (attempt < maxRateLimitRetries) {
        String? rawReset;
        for (final entry in refreshResp.headers.entries) {
          if (entry.key.toLowerCase() == 'ratelimit-reset') {
            rawReset = entry.value.trim();
            break;
          }
        }
        final resetHeader = int.tryParse(rawReset ?? '');
        final waitSeconds = (resetHeader != null && resetHeader > 0) ? resetHeader.clamp(1, 5) : 1;
        await delay(Duration(seconds: waitSeconds));
        continue;
      }
      throw const StorageException(StorageErrorKind.rateLimited, '天翼云盘令牌接口繁忙（触发全网限流），请稍后再试');
    }
    break;
  }

  if (refreshResp.statusCode >= 500) {
    throw StorageException(StorageErrorKind.network, '天翼云盘认证服务暂时不可用 (${refreshResp.statusCode})，请稍后再试');
  }
  if (refreshResp.statusCode == 401 || refreshResp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘授权已过期，请重新扫码授权');
  }
  final refreshMap = _decodeJsonMap(refreshResp, '刷新天翼云盘授权失败');
  final result = _intOrNull(refreshMap['result']);
  final nextAccessToken = _str(refreshMap['accessToken']);
  if ((result != null && result != 0) || nextAccessToken.isEmpty) {
    final msg = _str(refreshMap['msg']);
    throw StorageException(
      StorageErrorKind.unauthorized,
      msg.isNotEmpty ? '天翼云盘刷新令牌已失效 ($msg)，请重新扫码授权' : '天翼云盘刷新令牌已失效，请重新扫码授权',
    );
  }
  final nextRefreshToken = _str(refreshMap['refreshToken']).isNotEmpty
      ? _str(refreshMap['refreshToken'])
      : stale.refreshToken;
  final expiresIn = _intOrNull(refreshMap['expiresIn']) ?? 0;

  final sessionResp = await _getSessionByAccessToken(httpClient, accessToken: nextAccessToken);
  final sessionBodyStr = utf8.decode(sessionResp.bodyBytes, allowMalformed: true);
  if (_is189RateLimited(sessionResp, sessionBodyStr)) {
    throw const StorageException(StorageErrorKind.rateLimited, '天翼云盘请求过于频繁，请稍后再试');
  }
  if (sessionResp.statusCode >= 500) {
    throw StorageException(StorageErrorKind.network, '天翼云盘服务暂时不可用 (${sessionResp.statusCode})，请稍后再试');
  }
  if (sessionResp.statusCode == 401 || sessionResp.statusCode == 403) {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘授权已失效，请重新扫码授权');
  }
  final sessionMap = _decodeJsonMap(sessionResp, '获取天翼云盘新会话失败');
  _throwIfErrorPayload(sessionMap);

  final sessionKey = _str(sessionMap['sessionKey']);
  final sessionSecret = _str(sessionMap['sessionSecret']);
  if (sessionKey.isEmpty || sessionSecret.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘未返回新的会话密钥，请重新扫码授权');
  }

  final nowUnix = current.millisecondsSinceEpoch ~/ 1000;
  final expiresAt = expiresIn > 0 ? nowUnix + expiresIn : stale.expiresAt;
  return stale.copyWith(
    accessToken: nextAccessToken,
    refreshToken: nextRefreshToken,
    expiresAt: expiresAt,
    issuedAt: expiresAt > 0 ? nowUnix : stale.issuedAt,
    sessionKey: sessionKey,
    sessionSecret: sessionSecret,
  );
}

bool _is189RateLimited(http.Response resp, String bodyStr) =>
    resp.statusCode == 429 || bodyStr.toLowerCase().contains('too many requests');

Future<http.Response> _getSessionByAccessToken(http.Client httpClient, {required String accessToken}) {
  final uri = Uri.parse('$pan189ApiUrl/getSessionForPC.action').replace(
    queryParameters: {...pan189ClientSuffix(), 'returnType': 'JSON', 'appId': pan189AppId, 'accessToken': accessToken},
  );
  return _sendRawHttp(
    httpClient,
    'GET',
    uri,
    headers: {
      'Accept': 'application/json;charset=UTF-8',
      'Referer': pan189WebUrl,
      'User-Agent': pan189UserAgent,
      'X-Request-ID': _pan189Uuid.v4(),
    },
  );
}

Future<DirectDrivePage> pan189ListPage({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String folderId,
  required int pageNum,
  DateTime? now,
}) async {
  final effectiveFolderId = folderId.isEmpty ? pan189RootFolderId : folderId;
  final o = await _pan189ApiGet(
    httpClient,
    grant,
    '/listFiles.action',
    query: {
      'folderId': effectiveFolderId,
      'fileType': '0',
      'mediaAttr': '0',
      'iconOption': '5',
      'pageNum': '$pageNum',
      'pageSize': '$_pan189PageSize',
      'recursive': '0',
      'orderBy': 'filename',
      'descending': 'false',
    },
    now: now,
  );

  final ao = _asMap(o['fileListAO']) ?? const <String, dynamic>{};
  final rawFolders = _asList(ao['folderList']) ?? const <dynamic>[];
  final rawFiles = _asList(ao['fileList']) ?? const <dynamic>[];

  final items = <DirectDriveItem>[];
  for (final raw in rawFolders) {
    final m = _asMap(raw);
    if (m == null) continue;
    final id = _str(m['id']);
    final name = pan189NormalizeName(_str(m['name']));
    if (id.isEmpty || name.isEmpty || name == '.' || name == '..' || name.contains('/') || name.contains('\\')) {
      continue;
    }
    items.add((
      id: id,
      name: name,
      isDirectory: true,
      size: null,
      modifiedAt: pan189ParseTimestamp(m['lastOpTime']),
      createdAt: pan189ParseTimestamp(m['createDate']),
    ));
  }
  for (final raw in rawFiles) {
    final m = _asMap(raw);
    if (m == null) continue;
    final id = _str(m['id']);
    final name = pan189NormalizeName(_str(m['name']));
    if (id.isEmpty || name.isEmpty || name == '.' || name == '..' || name.contains('/') || name.contains('\\')) {
      continue;
    }
    items.add((
      id: id,
      name: name,
      isDirectory: false,
      size: _intOrNull(m['size']),
      modifiedAt: pan189ParseTimestamp(m['lastOpTime']),
      createdAt: pan189ParseTimestamp(m['createDate']),
    ));
  }

  final pageCount = rawFolders.length + rawFiles.length;
  final totalCount = _intOrNull(ao['count']) ?? pageCount;
  final hasMore = totalCount > 0 && pageCount >= _pan189PageSize;
  return (items: items, nextCursor: hasMore ? '${pageNum + 1}' : null);
}

Future<StorageLink> pan189ResolveLink({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  required String fileId,
  bool allowTestUrls = false,
  DateTime? now,
}) async {
  final o = await _pan189ApiGet(
    httpClient,
    grant,
    '/getFileDownloadUrl.action',
    query: {'fileId': fileId, 'dt': '3', 'flag': '1'},
    now: now,
  );
  var rawUrl = _str(o['fileDownloadUrl']).replaceAll('&amp;', '&');
  if (rawUrl.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '天翼云盘未返回文件下载地址');
  }
  if (rawUrl.startsWith('http://')) {
    final parsed = Uri.tryParse(rawUrl);
    final isLocalTest = allowTestUrls && parsed != null && (parsed.host == '127.0.0.1' || parsed.host == 'localhost');
    if (!isLocalTest) {
      rawUrl = 'https://${rawUrl.substring(7)}';
    }
  }
  final downloadUri = Uri.tryParse(rawUrl);
  if (downloadUri == null || downloadUri.host.isEmpty) {
    throw const StorageException(StorageErrorKind.other, '天翼云盘下载地址格式无效');
  }

  final req = http.Request('GET', downloadUri)
    ..followRedirects = false
    ..headers['User-Agent'] = pan189UserAgent;
  final http.StreamedResponse resp;
  try {
    resp = await httpClient.send(req).timeout(_pan189Timeout);
    await resp.stream.drain<void>();
  } on TimeoutException {
    throw const StorageException(StorageErrorKind.network, '获取天翼云盘直链超时');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接天翼云盘下载服务: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '天翼云盘直链请求失败: ${e.message}');
  }

  if (resp.statusCode == 301 ||
      resp.statusCode == 302 ||
      resp.statusCode == 303 ||
      resp.statusCode == 307 ||
      resp.statusCode == 308) {
    final location = resp.headers['location'] ?? '';
    if (location.isNotEmpty) {
      return StorageLink(downloadUri.resolveUri(Uri.parse(location)), headers: const {'User-Agent': pan189UserAgent});
    }
  }
  if (resp.statusCode ~/ 100 != 2) {
    throw StorageException(StorageErrorKind.other, '获取天翼云盘直链失败 (${resp.statusCode})');
  }
  return StorageLink(downloadUri, headers: const {'User-Agent': pan189UserAgent});
}

Future<DriveAccountSnapshot> pan189ProbeAccount({
  required http.Client httpClient,
  required OAuthDriveGrant grant,
  DateTime? now,
}) async {
  final o = await _pan189ApiGet(httpClient, grant, '/portal/getUserSizeInfo.action', now: now);
  final info = _asMap(o['cloudCapacityInfo']) ?? const <String, dynamic>{};
  final used = _nonNegIntOrNull(info['usedSize']);
  final total = _posIntOrNull(info['totalSize'] ?? o['totalSize']);
  return DriveAccountSnapshot(usedBytes: used, totalBytes: total);
}

Future<Map<String, dynamic>> _pan189ApiGet(
  http.Client httpClient,
  OAuthDriveGrant grant,
  String path, {
  Map<String, String>? query,
  DateTime? now,
}) async {
  if (grant.sessionKey.isEmpty || grant.sessionSecret.isEmpty) {
    throw const StorageException(StorageErrorKind.unauthorized, '缺少天翼云盘会话密钥，请重新扫码授权');
  }
  final uri = Uri.parse('$pan189ApiUrl$path').replace(queryParameters: {...pan189ClientSuffix(), ...?query});
  final dateGmt = pan189FormatHttpDate(now ?? clock.now());
  final signature = pan189SignHmac(
    sessionSecret: grant.sessionSecret,
    sessionKey: grant.sessionKey,
    method: 'GET',
    requestPath: uri.path,
    dateGmt: dateGmt,
  );
  final resp = await _sendRawHttp(
    httpClient,
    'GET',
    uri,
    headers: {
      'Accept': 'application/json;charset=UTF-8',
      'Referer': pan189WebUrl,
      'User-Agent': pan189UserAgent,
      'Date': dateGmt,
      'SessionKey': grant.sessionKey,
      'X-Request-ID': _pan189Uuid.v4(),
      'Signature': signature,
    },
  );

  if (resp.statusCode == 401) {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘会话已失效');
  }
  if (resp.statusCode == 429) {
    throw const StorageException(StorageErrorKind.rateLimited, '天翼云盘请求过于频繁，请稍后重试');
  }
  final rawText = utf8.decode(resp.bodyBytes, allowMalformed: true);
  if (rawText.contains('InvalidSessionKey') ||
      rawText.contains('userSessionBO is null') ||
      rawText.contains('UserInvalidOpenToken')) {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘会话已失效');
  }

  final map = _tryDecodeJsonMap(rawText);
  if (map == null) {
    throw const StorageException(StorageErrorKind.other, '天翼云盘返回了无法解析的数据');
  }
  _throwIfErrorPayload(map);
  if (resp.statusCode ~/ 100 != 2) {
    throw StorageException(StorageErrorKind.other, '天翼云盘请求失败 (${resp.statusCode})');
  }
  return map;
}

void _throwIfErrorPayload(Map<String, dynamic> map) {
  final resCode = _str(map['res_code']);
  final errorCode = _str(map['errorCode']);
  final code = _str(map['code']);
  final error = _str(map['error']);
  if (resCode == 'InvalidSessionKey' ||
      errorCode == 'InvalidSessionKey' ||
      code == 'InvalidSessionKey' ||
      resCode == 'UserInvalidOpenToken' ||
      errorCode == 'UserInvalidOpenToken') {
    throw const StorageException(StorageErrorKind.unauthorized, '天翼云盘会话已失效');
  }
  final hasResError = resCode.isNotEmpty && resCode != '0';
  final hasOtherError = errorCode.isNotEmpty || (code.isNotEmpty && code != '0') || error.isNotEmpty;
  if (hasResError || hasOtherError) {
    throw StorageException(StorageErrorKind.other, _extractErrorMessage(map) ?? '天翼云盘未能完成请求');
  }
}

String? _extractErrorMessage(Map<String, dynamic>? map) {
  if (map == null) return null;
  for (final key in const ['res_message', 'message', 'msg', 'error']) {
    final v = _str(map[key]);
    if (v.isNotEmpty) return v;
  }
  return null;
}

Future<http.Response> _sendRawHttp(
  http.Client client,
  String method,
  Uri uri, {
  Map<String, String>? headers,
  Object? body,
}) async {
  final req = http.Request(method, uri);
  if (headers != null) {
    req.headers.addAll(headers);
  }
  if (body is String) {
    req.body = body;
  } else if (body is Map<String, String>) {
    req.bodyFields = body;
  }
  try {
    final streamed = await client.send(req).timeout(_pan189Timeout);
    return await http.Response.fromStream(streamed).timeout(_pan189Timeout);
  } on TimeoutException {
    throw const StorageException(StorageErrorKind.network, '天翼云盘请求超时，请检查网络连接');
  } on SocketException catch (e) {
    throw StorageException(StorageErrorKind.network, '无法连接天翼云盘服务器: ${e.message}');
  } on http.ClientException catch (e) {
    throw StorageException(StorageErrorKind.network, '天翼云盘网络请求失败: ${e.message}');
  }
}

Map<String, dynamic> _decodeJsonMap(http.Response resp, String errorMessage) {
  final map = _tryDecodeJsonMap(utf8.decode(resp.bodyBytes, allowMalformed: true));
  if (map == null) {
    throw StorageException(StorageErrorKind.other, errorMessage.isNotEmpty ? errorMessage : '天翼云盘返回了无法解析的数据');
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

String? _matchRegex(String input, String pattern) => RegExp(pattern).firstMatch(input)?.group(1);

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
