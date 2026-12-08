import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../library_cloud/cloud_api_client.dart';
import '../direct_url_source.dart';
import '../http_range_reader.dart';
import '../oauth_drive_provider.dart';
import '../storage_driver.dart';
import '../storage_mount.dart';
import '../storage_path.dart';
import '../stream_proxy.dart';
import 'guangyapan_api.dart';
import 'oauth_drive_grant.dart';
import 'oplist_oauth.dart';
import 'pan139_api.dart';
import 'pan189_api.dart';

/// Direct client-side storage driver for supported cloud drive providers.
///
/// Tokens are stored encrypted on the client ([MountKeys.secretOAuthGrant])
/// and synchronized via `MemberLibrarySync`. File listing and download link
/// resolution talk directly to each provider's API from this device.
class OAuthDriveDriver extends StorageDriver implements NativeOnlyPlaybackSource, AccountProbeSource {
  OAuthDriveDriver(
    this.mount,
    this.session,
    this.proxy, {
    http.Client? httpClient,
    this.onGrantRotated,
    this.syncLatestGrant,
    this.onAuthExpired,
    @visibleForTesting this.allowTestUrls = false,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null {
    _grant = OAuthDriveGrant.tryParseJson(mount.secret(MountKeys.secretOAuthGrant));
  }

  static const String _graphApi = 'https://graph.microsoft.com/v1.0/me/drive';
  static const String _aliApi = 'https://openapi.alipan.com';
  static const String _baiduApi = 'https://pan.baidu.com/rest/2.0';
  static const String _baiduQuotaApi = 'https://pan.baidu.com/api/quota';
  static const String _quarkApi = 'https://open-api-drive.quark.cn';
  static const String _pan115Api = 'https://proapi.115.com/open';
  static const String _pan123Api = 'https://open-api.123pan.com/api';
  static const String _fnRefreshUrl = 'https://oauth.fnnas.com/api/v1/oauth/refreshToken';
  static const String _driveUserAgent = 'TTPlay/1.0';
  static const Duration _requestTimeout = Duration(seconds: 20);
  static const Duration _accountCacheTtl = Duration(minutes: 2);
  static const Uuid _uuid = Uuid();

  final StorageMount mount;
  final CloudApiClient? Function() session;
  final StreamProxy proxy;
  final FutureOr<void> Function(OAuthDriveGrant grant)? onGrantRotated;
  final Future<OAuthDriveGrant?> Function()? syncLatestGrant;
  final VoidCallback? onAuthExpired;
  final bool allowTestUrls;

  final http.Client _http;
  final bool _ownsHttp;
  final HttpClient _local = HttpClient();
  late final HttpRangeReader _reader = HttpRangeReader(_local);

  OAuthDriveGrant? _grant;
  Future<OAuthDriveGrant>? _inFlightRefresh;
  DriveAccountSnapshot? _cachedAccountSnapshot;
  String? _cachedAccountAccessToken;
  DateTime? _accountSnapshotExpiresAt;
  Future<DriveAccountSnapshot>? _inFlightAccountProbe;
  DateTime? _lastGuangyapanListAt;
  bool _closed = false;

  @override
  StorageKind get kind => StorageKind.oauthDrive;

  @override
  bool get nativeStreamEnabled => true;

  String get _providerId => mount.configString(MountKeys.driveProvider) ?? _grant?.provider ?? '';

  String get _mountRootId {
    final configured = mount.configString(MountKeys.driveRoot);
    if (configured == null || configured.isEmpty || configured == 'root') {
      return _physicalRootId(_providerId);
    }
    return configured;
  }

  static String _physicalRootId(String provider) => switch (provider) {
    'baidu' || '139' => '/',
    'onedrive-personal' || 'aliyun' => 'root',
    '189' => pan189RootFolderId,
    'guangyapan' => guangyapanRootFolderId,
    _ => '0',
  };

  void _clearAccountSnapshotCache() {
    _cachedAccountSnapshot = null;
    _cachedAccountAccessToken = null;
    _accountSnapshotExpiresAt = null;
  }

  /// Adopts a fresher token rotated by another sibling mount of the same account.
  void adoptGrant(OAuthDriveGrant grant) {
    if (_closed) return;
    if (_grant == null || grant.provider == _grant!.provider && grant.subject == _grant!.subject) {
      if (_grant?.accessToken != grant.accessToken) {
        _clearAccountSnapshotCache();
      }
      _grant = grant;
    }
  }

  @override
  void seedAccountSnapshot(DriveAccountSnapshot snapshot) {
    if (_closed) return;
    _cachedAccountSnapshot = snapshot;
    _cachedAccountAccessToken = _grant?.accessToken;
    _accountSnapshotExpiresAt = clock.now().add(_accountCacheTtl);
  }

  OAuthDriveGrant _requireGrant() {
    final g = _grant;
    if (g == null) {
      onAuthExpired?.call();
      throw const StorageException(StorageErrorKind.unauthorized, '网盘尚未授权，请重新登录');
    }
    return g;
  }

  /// Forces an OAuth token refresh regardless of local expiry timestamp and
  /// awaits credential persistence via [onGrantRotated].
  Future<OAuthDriveGrant> refreshToken() async {
    final refreshed = await _ensureValidGrant(force: true);
    _clearAccountSnapshotCache();
    return refreshed;
  }

  Future<OAuthDriveGrant> _ensureValidGrant({bool force = false, OAuthDriveGrant? failedGrant}) async {
    final activeRefresh = _inFlightRefresh;
    if (activeRefresh != null) {
      return activeRefresh;
    }
    final current = _requireGrant();
    if (failedGrant != null && current.accessToken != failedGrant.accessToken) {
      return current;
    }
    if (!force) {
      final now = clock.now();
      if (current.refreshToken.isNotEmpty) {
        if (!current.isExpiringSoon(now: now)) {
          return current;
        }
      } else {
        if (current.isExpired(now: now)) {
          onAuthExpired?.call();
          throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已过期，请重新授权');
        }
        return current;
      }
    }
    final job = _refreshGrant(current, forceTokenRefresh: force && failedGrant == null).whenComplete(() {
      _inFlightRefresh = null;
    });
    _inFlightRefresh = job;
    return job;
  }

  Future<OAuthDriveGrant> _refreshGrant(OAuthDriveGrant stale, {bool forceTokenRefresh = false}) async {
    final allowSessionOnly189 =
        stale.provider == OAuthDriveProvider.pan189.id && !forceTokenRefresh && stale.accessToken.isNotEmpty;
    if (stale.refreshToken.isEmpty && !allowSessionOnly189) {
      onAuthExpired?.call();
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效，请重新授权');
    }
    try {
      final OAuthDriveGrant refreshed;
      if (stale.provider == OAuthDriveProvider.quarkFn.id) {
        refreshed = await _refreshFnDirectly(stale);
      } else if (stale.provider == OAuthDriveProvider.pan189.id) {
        refreshed = await pan189RefreshGrant(
          httpClient: _http,
          stale: stale,
          now: clock.now(),
          forceTokenRefresh: forceTokenRefresh,
        );
      } else if (stale.provider == OAuthDriveProvider.guangyapan.id) {
        refreshed = await guangyapanRefreshGrant(httpClient: _http, stale: stale, now: clock.now());
      } else if (stale.provider == OAuthDriveProvider.pan139.id) {
        refreshed = await pan139RefreshGrant(httpClient: _http, stale: stale, now: clock.now());
      } else if (stale.usesOplistRefresh) {
        refreshed = await refreshOplistGrant(
          httpClient: _http,
          stale: stale,
          allowTestUrls: allowTestUrls,
          now: clock.now(),
        );
      } else {
        refreshed = await _refreshViaServer(stale);
      }
      _grant = refreshed;
      _clearAccountSnapshotCache();
      await onGrantRotated?.call(refreshed);
      return refreshed;
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) {
        if (syncLatestGrant != null) {
          final synced = await syncLatestGrant!();
          if (synced != null &&
              (synced.accessToken != stale.accessToken || synced.refreshToken != stale.refreshToken)) {
            _grant = synced;
            _clearAccountSnapshotCache();
            return synced;
          }
        }
        onAuthExpired?.call();
      }
      rethrow;
    }
  }

  Future<OAuthDriveGrant> _refreshFnDirectly(OAuthDriveGrant stale) async {
    final resp = await _sendRaw(
      'POST',
      Uri.parse(_fnRefreshUrl),
      headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'authType': 4, 'trimAppId': stale.effectiveFnApp, 'refreshToken': stale.refreshToken}),
    );
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw const StorageException(StorageErrorKind.unauthorized, '夸克授权已失效，请重新授权');
    }
    final o = _decodeJsonResponse(resp, refreshContext: true);
    final data = _asMap(o['data']) ?? const <String, dynamic>{};
    final tokenInfo = _asMap(data['tokenInfo']) ?? data;
    final accessToken = _str(tokenInfo['accessToken']);
    if (accessToken.isEmpty) {
      throw const StorageException(StorageErrorKind.unauthorized, '夸克授权已失效，请重新授权');
    }
    final refreshToken = _str(tokenInfo['refreshToken']).isNotEmpty
        ? _str(tokenInfo['refreshToken'])
        : stale.refreshToken;
    final nowUnix = clock.now().millisecondsSinceEpoch ~/ 1000;
    final life = _int(tokenInfo['expiresIn']);
    final expiresAt = life > 0 ? nowUnix + life : 0;
    final fnClientId = _str(tokenInfo['appId']).isNotEmpty ? _str(tokenInfo['appId']) : stale.fnClientId;
    final fnSignKey = _str(tokenInfo['signKey']).isNotEmpty ? _str(tokenInfo['signKey']) : stale.fnSignKey;
    return stale.copyWith(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      issuedAt: expiresAt > 0 ? nowUnix : 0,
      fnClientId: fnClientId,
      fnSignKey: fnSignKey,
    );
  }

  Future<OAuthDriveGrant> _refreshViaServer(OAuthDriveGrant stale) async {
    final api = session();
    if (api == null) {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已过期，请先登录 TTPlay 服务器以刷新令牌');
    }
    try {
      final resp = await api.postJson(
        '/api/v1/drive/oauth/${Uri.encodeComponent(stale.provider)}/refresh',
        body: {'refresh_token': stale.refreshToken},
      );
      final accessToken = _str(resp['access_token']);
      if (accessToken.isEmpty) {
        throw const StorageException(StorageErrorKind.other, '服务器返回了空的刷新令牌');
      }
      final refreshToken = _str(resp['refresh_token']).isNotEmpty ? _str(resp['refresh_token']) : stale.refreshToken;
      final expiresRaw = resp['expires_at'];
      final expiresAt = switch (expiresRaw) {
        final int v => v,
        final num v => v.toInt(),
        final String v => int.tryParse(v) ?? 0,
        _ => 0,
      };
      final nowUnix = clock.now().millisecondsSinceEpoch ~/ 1000;
      return stale.copyWith(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: expiresAt,
        issuedAt: expiresAt > 0 ? nowUnix : 0,
      );
    } on CloudApiException catch (e) {
      final kind = switch (e.statusCode) {
        401 || 403 || 409 => StorageErrorKind.unauthorized,
        429 => StorageErrorKind.rateLimited,
        _ => StorageErrorKind.network,
      };
      throw StorageException(kind, e.message);
    } on SocketException catch (e) {
      throw StorageException(StorageErrorKind.network, '无法连接 TTPlay 服务器刷新网盘授权: $e');
    } on TimeoutException {
      throw const StorageException(StorageErrorKind.network, '连接 TTPlay 服务器刷新网盘授权超时');
    }
  }

  Future<T> _withAuthRetry<T>(Future<T> Function(OAuthDriveGrant grant) op) async {
    final grant = await _ensureValidGrant();
    try {
      return await op(grant);
    } on StorageException catch (e) {
      if (e.kind != StorageErrorKind.unauthorized) rethrow;
      final refreshed = await _ensureValidGrant(force: true, failedGrant: grant);
      try {
        return await op(refreshed);
      } on StorageException catch (retryError) {
        if (retryError.kind == StorageErrorKind.unauthorized) {
          onAuthExpired?.call();
        }
        rethrow;
      }
    }
  }

  Future<http.Response> _sendRaw(String method, Uri uri, {Map<String, String>? headers, Object? body}) async {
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
      final streamed = await _http.send(req).timeout(_requestTimeout);
      return await http.Response.fromStream(streamed).timeout(_requestTimeout);
    } on TimeoutException {
      throw const StorageException(StorageErrorKind.network, '网盘请求超时，请检查网络连接');
    } on SocketException catch (e) {
      throw StorageException(StorageErrorKind.network, '无法连接网盘服务器: ${e.message}');
    } on http.ClientException catch (e) {
      throw StorageException(StorageErrorKind.network, '网盘网络请求失败: ${e.message}');
    }
  }

  Map<String, dynamic> _decodeJsonResponse(http.Response resp, {bool refreshContext = false}) {
    if (resp.statusCode == 401) {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    if (resp.statusCode == 429) {
      throw const StorageException(StorageErrorKind.rateLimited, '网盘请求受限，请稍后重试');
    }
    if (resp.statusCode == 404) {
      throw const StorageException(StorageErrorKind.notFound, '网盘目录或文件不存在');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (_) {
      throw const StorageException(StorageErrorKind.other, '网盘返回了无法解析的数据');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const StorageException(StorageErrorKind.other, '网盘返回了无效的响应结构');
    }
    final o = decoded;
    final code = _str(o['code']);
    final errno = _str(o['errno']);
    final errorStr = _str(o['error']);

    if (errorStr == 'invalid_grant' || errorStr == 'invalid_token') {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    if (errno == '-6' || errno == '111' || errno == '11001') {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    if (errno == '14001' && _str(o['error_info']).contains('access_token')) {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    final errorCode = _str(o['error_code']);
    if (errorCode == '110' || errorCode == '111') {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    if (code == 'AccessTokenInvalid' || code == 'AccessTokenExpired' || code == '401') {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    if (code == '429') {
      throw const StorageException(StorageErrorKind.rateLimited, '网盘请求受限，请稍后重试');
    }
    if (o['state'] == false && (code == '99' || code.startsWith('401'))) {
      throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效');
    }
    final apiFailure = code.isNotEmpty && code != '0' && code != '200';
    final vendorFailure = (errno.isNotEmpty && errno != '0') || _int(o['error_code']) != 0 || _int(o['status']) < 0;
    if (resp.statusCode ~/ 100 != 2 || apiFailure || vendorFailure || o['state'] == false || errorStr.isNotEmpty) {
      if (refreshContext) {
        throw const StorageException(StorageErrorKind.unauthorized, '网盘授权已失效，请重新授权');
      }
      throw const StorageException(StorageErrorKind.other, '网盘未能完成请求');
    }
    return o;
  }

  Future<Map<String, dynamic>> _api(
    OAuthDriveGrant grant,
    String method,
    String endpoint, {
    Map<String, String>? query,
    Object? jsonBody,
    Map<String, String>? formBody,
  }) async {
    var uri = Uri.parse(endpoint);
    final q = Map<String, String>.from(uri.queryParameters);
    if (query != null) {
      q.addAll(query);
    }
    final headers = <String, String>{'Accept': 'application/json', 'Authorization': 'Bearer ${grant.accessToken}'};
    switch (grant.provider) {
      case 'baidu':
        headers.remove('Authorization');
        q['access_token'] = grant.accessToken;
      case '123':
        headers['Platform'] = 'open_platform';
      case '115':
        headers['User-Agent'] = _driveUserAgent;
      case 'quark-fn':
        if (grant.fnClientId.isEmpty || grant.fnSignKey.isEmpty) {
          throw const StorageException(StorageErrorKind.unauthorized, '缺少夸克 FN 签名凭据，请重新授权');
        }
        headers.remove('Authorization');
        final ts = clock.now().millisecondsSinceEpoch.toString();
        final sig = sha256.convert(utf8.encode('$method&${uri.path}&$ts&${grant.fnSignKey}')).toString();
        headers['x-pan-tm'] = ts;
        headers['x-pan-token'] = sig;
        headers['x-pan-client-id'] = grant.fnClientId;
        q['req_id'] = _uuid.v4();
        q['access_token'] = grant.accessToken;
    }
    if (q.isNotEmpty) {
      uri = uri.replace(queryParameters: q);
    }
    Object? body;
    if (jsonBody != null) {
      headers['Content-Type'] = 'application/json';
      body = jsonEncode(jsonBody);
    } else if (formBody != null) {
      headers['Content-Type'] = 'application/x-www-form-urlencoded';
      body = formBody;
    }
    final resp = await _sendRaw(method, uri, headers: headers, body: body);
    return _decodeJsonResponse(resp);
  }

  @override
  Future<void> check() async {
    await _withAuthRetry((grant) => _listPage(grant, _mountRootId, null));
  }

  @override
  Future<DriveAccountSnapshot> probeAccount() {
    final grant = _grant;
    final now = clock.now();
    if (grant != null && grant.isExpired(now: now)) {
      _clearAccountSnapshotCache();
    } else if (_cachedAccountSnapshot != null &&
        _cachedAccountAccessToken == grant?.accessToken &&
        _accountSnapshotExpiresAt != null &&
        now.isBefore(_accountSnapshotExpiresAt!)) {
      return Future.value(_cachedAccountSnapshot!);
    }
    final active = _inFlightAccountProbe;
    if (active != null) return active;
    late final Future<DriveAccountSnapshot> job;
    job = _withAuthRetry(_fetchAccountSnapshot)
        .then((snapshot) {
          if (!_closed) {
            _cachedAccountSnapshot = snapshot;
            _cachedAccountAccessToken = _grant?.accessToken;
            _accountSnapshotExpiresAt = clock.now().add(_accountCacheTtl);
          }
          return snapshot;
        })
        .whenComplete(() {
          if (identical(_inFlightAccountProbe, job)) {
            _inFlightAccountProbe = null;
          }
        });
    _inFlightAccountProbe = job;
    return job;
  }

  Future<DriveAccountSnapshot> _fetchAccountSnapshot(OAuthDriveGrant grant) async {
    switch (grant.provider) {
      case 'quark-fn':
        final o = await _api(grant, 'GET', '$_quarkApi/open/v1/user/info');
        final data = _asMap(o['data']) ?? const <String, dynamic>{};
        return _parseQuarkFnAccountSnapshot(data);

      case '115':
        final o = await _api(grant, 'GET', '$_pan115Api/user/info');
        final data = _asMap(o['data']) ?? const <String, dynamic>{};
        return _parse115AccountSnapshot(data);

      case '123':
        final o = await _api(grant, 'GET', '$_pan123Api/v1/user/info');
        final data = _asMap(o['data']) ?? const <String, dynamic>{};
        return _parse123AccountSnapshot(data);

      case 'aliyun':
        final spaceFuture = _fetchAliyunSpaceInfo(grant);
        final vipFuture = _fetchAliyunVipInfo(grant);
        final space = await spaceFuture;
        final vip = await vipFuture;
        final personal = _asMap(space['personal_space_info']) ?? const <String, dynamic>{};
        final used = _nonNegIntOrNull(personal['used_size'] ?? space['used_size']);
        final total = _posIntOrNull(personal['total_size'] ?? space['total_size']);
        return DriveAccountSnapshot(
          memberTier: _parseAliyunMemberTier(vip, now: clock.now()),
          usedBytes: used,
          totalBytes: total,
        );

      case 'baidu':
        final uinfoFuture = _api(grant, 'GET', '$_baiduApi/xpan/nas', query: const {'method': 'uinfo'});
        final quotaFuture = _fetchBaiduQuota(grant);
        final uinfo = await uinfoFuture;
        final quota = await quotaFuture;
        final tier = switch (_intOrNull(uinfo['vip_type'])) {
          0 => 'NORMAL',
          1 => 'VIP',
          2 => 'SUPER_VIP',
          _ => null,
        };
        return DriveAccountSnapshot(
          memberTier: tier,
          usedBytes: _nonNegIntOrNull(quota?['used']),
          totalBytes: _posIntOrNull(quota?['total']),
        );

      case 'onedrive-personal':
        final o = await _api(grant, 'GET', _graphApi);
        final quota = _asMap(o['quota']) ?? const <String, dynamic>{};
        return DriveAccountSnapshot(
          memberTier: null,
          usedBytes: _nonNegIntOrNull(quota['used']),
          totalBytes: _posIntOrNull(quota['total']),
        );

      case '189':
        return pan189ProbeAccount(httpClient: _http, grant: grant, now: clock.now());

      case 'guangyapan':
        return guangyapanProbeAccount(httpClient: _http, grant: grant);

      case '139':
        final resolved = await _ensurePan139Host(grant);
        return pan139ProbeAccount(
          httpClient: _http,
          grant: resolved.grant,
          personalHost: resolved.host,
          now: clock.now(),
        );

      default:
        await _listPage(grant, _mountRootId, null);
        return const DriveAccountSnapshot();
    }
  }

  Future<({String host, OAuthDriveGrant grant})> _ensurePan139Host(OAuthDriveGrant grant) async {
    if (grant.apiHost.trim().isNotEmpty) {
      return (host: grant.apiHost.trim(), grant: grant);
    }
    final info = pan139ParseAuthorization(grant.accessToken);
    final host = await pan139QueryRoutePolicy(
      httpClient: _http,
      authorizationBase64: info.rawBase64,
      account: info.account,
      now: clock.now(),
    );
    final updated = grant.copyWith(apiHost: host);
    if (_grant?.accessToken == grant.accessToken) {
      _grant = updated;
    }
    await onGrantRotated?.call(updated);
    return (host: host, grant: updated);
  }

  Future<Map<String, dynamic>> _fetchAliyunSpaceInfo(OAuthDriveGrant grant) async {
    try {
      return await _api(grant, 'POST', '$_aliApi/adrive/v1.0/user/getSpaceInfo', jsonBody: const <String, dynamic>{});
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) rethrow;
      return _api(grant, 'POST', '$_aliApi/adrive/v1.0/user/getDriveInfo', jsonBody: const <String, dynamic>{});
    }
  }

  Future<Map<String, dynamic>?> _fetchAliyunVipInfo(OAuthDriveGrant grant) async {
    try {
      return await _api(grant, 'POST', '$_aliApi/business/v1.0/user/getVipInfo', jsonBody: const <String, dynamic>{});
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) rethrow;
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetchBaiduQuota(OAuthDriveGrant grant) async {
    try {
      return await _api(grant, 'GET', _baiduQuotaApi, query: const {'checkfree': '1', 'checkexpire': '1'});
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) rethrow;
      return null;
    }
  }

  static DriveAccountSnapshot _parseQuarkFnAccountSnapshot(Map<String, dynamic> data) {
    final nestedCapacity = _asMap(data['capacity']) ?? _asMap(data['capacity_info']) ?? _asMap(data['space_info']);
    final nestedVip = _asMap(data['vip_info']) ?? _asMap(data['member_info']);
    final used = _firstNonNegInt([
      data['use_capacity'],
      data['used_capacity'],
      data['used_space'],
      data['used_size'],
      data['used'],
      nestedCapacity?['use_capacity'],
      nestedCapacity?['used_capacity'],
      nestedCapacity?['used_space'],
      nestedCapacity?['used_size'],
      nestedCapacity?['used'],
    ]);
    final total = _firstPosInt([
      data['total_capacity'],
      data['total_space'],
      data['total_size'],
      data['total'],
      nestedCapacity?['total_capacity'],
      nestedCapacity?['total_space'],
      nestedCapacity?['total_size'],
      nestedCapacity?['total'],
    ]);
    final rawTier = [
      data['member_type'],
      data['vip_type'],
      data['member_level'],
      data['vip_level'],
      data['vip_name'],
      data['member_name'],
      data['is_vip'],
      nestedVip?['member_type'],
      nestedVip?['vip_type'],
      nestedVip?['level'],
      nestedVip?['name'],
    ].map(_normalizeVipValue).whereType<String>().firstOrNull;
    return DriveAccountSnapshot(memberTier: rawTier, usedBytes: used, totalBytes: total);
  }

  static DriveAccountSnapshot _parse115AccountSnapshot(Map<String, dynamic> data) {
    final rtSpace = _asMap(data['rt_space_info']);
    final spaceInfo = _asMap(data['space_info']);
    final allUse = _asMap(rtSpace?['all_use']) ?? _asMap(spaceInfo?['all_use']);
    final allTotal = _asMap(rtSpace?['all_total']) ?? _asMap(spaceInfo?['all_total']);
    final used = _firstNonNegInt([allUse?['size'], spaceInfo?['used_size'], spaceInfo?['all_use']]);
    final total = _firstPosInt([allTotal?['size'], spaceInfo?['total_size'], spaceInfo?['all_total']]);
    final vipInfo = _asMap(data['vip_info']);
    final levelName = _str(vipInfo?['level_name']).trim();
    final tier = levelName.isNotEmpty ? levelName : _normalizeVipValue(data['vip']);
    return DriveAccountSnapshot(memberTier: tier, usedBytes: used, totalBytes: total);
  }

  static DriveAccountSnapshot _parse123AccountSnapshot(Map<String, dynamic> data) {
    final used = _nonNegIntOrNull(data['spaceUsed']);
    final perm = _int(data['spacePermanent']);
    final temp = _int(data['spaceTemp']);
    final fallbackTotal = _posIntOrNull(data['spaceTotal']);
    final computedTotal = perm + (temp > 0 ? temp : 0);
    final total = computedTotal > 0 ? computedTotal : fallbackTotal;

    String? tier;
    final vipList = _asList(data['vipInfo']);
    if (vipList != null && vipList.isNotEmpty) {
      final first = _asMap(vipList.first);
      if (first != null) {
        final label = _str(first['vipLabel']).trim();
        if (label.isNotEmpty) {
          tier = label;
        } else {
          tier = switch (_intOrNull(first['vipLevel'])) {
            1 => 'VIP',
            2 => 'SUPER_VIP',
            3 => '永久 VIP',
            _ => null,
          };
        }
      }
    }
    tier ??= _normalizeVipValue(data['vip']);
    return DriveAccountSnapshot(memberTier: tier, usedBytes: used, totalBytes: total);
  }

  static String? _parseAliyunMemberTier(Map<String, dynamic>? vip, {DateTime? now}) {
    if (vip == null) return null;
    final rights = _asMap(vip['personal_rights_info']);
    if (rights != null && rights['is_expires'] != true) {
      final spuId = _str(rights['spu_id']).trim().toLowerCase();
      final rightsName = _str(rights['name']).trim();
      if (spuId == 'non-vip' || rightsName == '普通用户' || rightsName == '非会员') {
        return 'NORMAL';
      }
      if (rightsName.isNotEmpty) {
        return rightsName;
      }
    }
    final identity = _str(vip['identity']).trim().toLowerCase();
    switch (identity) {
      case 'member' || 'normal':
        return 'NORMAL';
      case 'svip' || 'vip':
        final rawExpire = _int(vip['expire']);
        final expireSeconds = rawExpire > 1000000000000 ? rawExpire ~/ 1000 : rawExpire;
        final nowUnix = (now ?? clock.now()).millisecondsSinceEpoch ~/ 1000;
        if (expireSeconds > 0 && expireSeconds <= nowUnix) {
          return 'NORMAL';
        }
        return identity == 'svip' ? 'SUPER_VIP' : 'VIP';
      default:
        return identity.isEmpty ? null : vip['identity'].toString().trim();
    }
  }

  static String? _normalizeVipValue(Object? value) {
    switch (value) {
      case null:
        return null;
      case final bool b:
        return b ? 'VIP' : 'NORMAL';
      case final int i:
        return switch (i) {
          0 => 'NORMAL',
          1 => 'VIP',
          >= 2 => 'SUPER_VIP',
          _ => null,
        };
      case final num n:
        return _normalizeVipValue(n.toInt());
      case final String s:
        final trimmed = s.trim();
        if (trimmed.isEmpty) return null;
        if (trimmed == 'true') return 'VIP';
        if (trimmed == 'false') return 'NORMAL';
        final parsed = int.tryParse(trimmed);
        if (parsed != null) return _normalizeVipValue(parsed);
        return trimmed;
      default:
        return null;
    }
  }

  @override
  Future<List<StorageEntry>> list(String path, {StorageEntry? parent}) async {
    final normalized = StoragePath.normalize(path);
    final id = parent?.id ?? (normalized == StoragePath.root ? _mountRootId : (await stat(normalized)).id!);
    final result = <StorageEntry>[];
    final seen = <String>{};
    String? cursor;
    do {
      final page = await _withAuthRetry((grant) => _listPage(grant, id, cursor));
      for (final item in page.items) {
        result.add(
          StorageEntry(
            path: StoragePath.join(normalized, item.name),
            name: item.name,
            isDirectory: item.isDirectory,
            id: item.id,
            size: item.size,
            createdAt: item.createdAt,
            modifiedAt: item.modifiedAt,
          ),
        );
      }
      cursor = page.nextCursor;
      if (cursor != null && cursor.isNotEmpty && !seen.add(cursor)) {
        throw const StorageException(StorageErrorKind.network, '网盘返回了重复的分页游标');
      }
    } while (cursor != null && cursor.isNotEmpty);
    return result;
  }

  Future<({List<_DriveItem> items, String? nextCursor})> _listPage(
    OAuthDriveGrant grant,
    String parentId,
    String? cursor,
  ) async {
    final offset = int.tryParse(cursor ?? '') ?? 0;
    Map<String, dynamic> o;
    List<dynamic>? rawList;
    var next = '';

    switch (grant.provider) {
      case 'onedrive-personal':
        String endpoint;
        Map<String, String>? q;
        if (cursor != null && cursor.isNotEmpty) {
          final cursorUri = Uri.tryParse(cursor);
          if (cursorUri == null ||
              !_isSecureUri(cursorUri) ||
              (!allowTestUrls && (cursorUri.host != 'graph.microsoft.com' || !cursorUri.path.startsWith('/v1.0/')))) {
            throw const StorageException(StorageErrorKind.other, '网盘分页游标无效');
          }
          endpoint = cursor;
        } else {
          endpoint = parentId == 'root'
              ? '$_graphApi/root/children'
              : '$_graphApi/items/${Uri.encodeComponent(parentId)}/children';
          q = const {r'$select': 'id,name,size,folder,file,package,lastModifiedDateTime,createdDateTime'};
        }
        o = await _api(grant, 'GET', endpoint, query: q);
        rawList = _asList(o['value']);
        next = _str(o['@odata.nextLink']);

      case 'aliyun':
        o = await _api(
          grant,
          'POST',
          '$_aliApi/adrive/v1.0/openFile/list',
          jsonBody: {'drive_id': grant.space, 'parent_file_id': parentId, 'limit': 100, 'marker': cursor ?? ''},
        );
        rawList = _asList(o['items']);
        next = _str(o['next_marker']);

      case 'baidu':
        o = await _api(
          grant,
          'GET',
          '$_baiduApi/xpan/file',
          query: {'method': 'list', 'dir': parentId, 'start': '$offset', 'limit': '1000'},
        );
        rawList = _asList(o['list']);
        if (rawList != null && rawList.length == 1000) {
          next = '${offset + rawList.length}';
        }

      case '115':
        o = await _api(
          grant,
          'GET',
          '$_pan115Api/ufile/files',
          query: {'cid': parentId, 'offset': '$offset', 'limit': '100', 'show_dir': '1', 'cur': '1'},
        );
        rawList = _asList(o['data']);
        if (rawList != null && rawList.isNotEmpty && offset + rawList.length < _int(o['count'])) {
          next = '${offset + rawList.length}';
        }

      case '123':
        final q = <String, String>{
          'parentFileId': parentId,
          'limit': '100',
          'trashed': 'false',
          if (cursor != null && cursor.isNotEmpty) 'lastFileId': cursor,
        };
        o = await _api(grant, 'GET', '$_pan123Api/v2/file/list', query: q);
        final data = _asMap(o['data']) ?? const <String, dynamic>{};
        rawList = _asList(data['fileList']);
        next = _str(data['lastFileId']);
        if (next == '-1') next = '';

      case 'quark-fn':
        final body = <String, dynamic>{'parent_fid': parentId, 'size': 100, 'sort': 'file_name:asc'};
        if (cursor != null && cursor.isNotEmpty) {
          try {
            body['query_cursor'] = jsonDecode(cursor);
          } catch (_) {
            throw const StorageException(StorageErrorKind.other, '网盘分页游标无效');
          }
        }
        o = await _api(grant, 'POST', '$_quarkApi/open/v1/file/list', jsonBody: body);
        final data = _asMap(o['data']) ?? const <String, dynamic>{};
        rawList = _asList(data['file_list']);
        final cur = _asMap(data['next_query_cursor']);
        if (cur != null && _str(cur['token']).isNotEmpty && data['last_page'] != true) {
          next = jsonEncode(cur);
        }

      case '189':
        final pageNum = (int.tryParse(cursor ?? '') ?? 1).clamp(1, 1000000);
        final page = await pan189ListPage(
          httpClient: _http,
          grant: grant,
          folderId: parentId,
          pageNum: pageNum,
          now: clock.now(),
        );
        return (
          items: [
            for (final item in page.items)
              _DriveItem(
                id: item.id,
                name: item.name,
                isDirectory: item.isDirectory,
                size: item.size,
                modifiedAt: item.modifiedAt,
                createdAt: item.createdAt,
              ),
          ],
          nextCursor: page.nextCursor,
        );

      case 'guangyapan':
        if (cursor != null && cursor.isNotEmpty && !allowTestUrls) {
          final lastAt = _lastGuangyapanListAt;
          if (lastAt != null) {
            final elapsed = clock.now().difference(lastAt);
            const minGap = Duration(milliseconds: 500);
            if (elapsed < minGap) {
              await Future<void>.delayed(minGap - elapsed);
            }
          }
        }
        _lastGuangyapanListAt = clock.now();
        final page = await guangyapanListPage(httpClient: _http, grant: grant, parentId: parentId, page: offset);
        return (
          items: [
            for (final item in page.items)
              _DriveItem(
                id: item.id,
                name: item.name,
                isDirectory: item.isDirectory,
                size: item.size,
                modifiedAt: item.modifiedAt,
                createdAt: item.createdAt,
              ),
          ],
          nextCursor: page.nextCursor,
        );

      case '139':
        final resolved = await _ensurePan139Host(grant);
        final page = await pan139ListPage(
          httpClient: _http,
          grant: resolved.grant,
          personalHost: resolved.host,
          parentFileId: parentId,
          cursor: cursor,
          now: clock.now(),
        );
        return (
          items: [
            for (final item in page.items)
              _DriveItem(
                id: item.id,
                name: item.name,
                isDirectory: item.isDirectory,
                size: item.size,
                modifiedAt: item.modifiedAt,
                createdAt: item.createdAt,
              ),
          ],
          nextCursor: page.nextCursor,
        );

      default:
        throw StorageException(StorageErrorKind.unsupported, '不支持的网盘类型: ${grant.provider}');
    }

    if (rawList == null) {
      throw const StorageException(StorageErrorKind.other, '网盘目录列表格式无效');
    }

    final items = <_DriveItem>[];
    for (final raw in rawList) {
      final f = _asMap(raw);
      if (f == null) continue;
      String id = '';
      String name = '';
      bool isDirectory = false;
      int? size;
      DateTime? modifiedAt;
      DateTime? createdAt;

      switch (grant.provider) {
        case 'onedrive-personal':
          id = _str(f['id']);
          isDirectory = f['folder'] != null;
          name = _str(f['name']);
          size = isDirectory ? null : _intOrNull(f['size']);
          modifiedAt = _parseTimestamp(f['lastModifiedDateTime']);
          createdAt = _parseTimestamp(f['createdDateTime']);
        case 'aliyun':
          id = _str(f['file_id']);
          isDirectory = _str(f['type']) == 'folder';
          name = _str(f['name']);
          size = isDirectory ? null : _intOrNull(f['size']);
          modifiedAt = _firstTimestamp([f['updated_at'], f['local_modified_at']]);
          createdAt = _firstTimestamp([f['created_at'], f['local_created_at']]);
        case 'quark-fn':
          id = _str(f['fid']);
          isDirectory = _str(f['file_type']) == '0';
          name = _str(f['filename']);
          size = isDirectory ? null : _intOrNull(f['size']);
          modifiedAt = _firstTimestamp([f['updated_at'], f['update_time'], f['l_updated_at'], f['mtime']]);
          createdAt = _firstTimestamp([f['created_at'], f['create_time'], f['l_created_at'], f['ctime']]);
        case 'baidu':
          isDirectory = _str(f['isdir']) == '1';
          id = isDirectory ? _str(f['path']) : _str(f['fs_id']);
          name = _str(f['server_filename']);
          size = isDirectory ? null : _intOrNull(f['size']);
          modifiedAt = _firstTimestamp([f['server_mtime'], f['local_mtime']]);
          createdAt = _firstTimestamp([f['server_ctime'], f['local_ctime']]);
        case '123':
          if (_int(f['trashed']) != 0) continue;
          id = _str(f['fileId']);
          isDirectory = _str(f['type']) == '1';
          name = _str(f['filename']);
          size = isDirectory ? null : _intOrNull(f['size']);
          modifiedAt = _firstTimestamp([f['updateAt'], f['updatedAt']]);
          createdAt = _firstTimestamp([f['createAt'], f['createdAt']]);
        case '115':
          isDirectory = _str(f['fc']) == '0';
          final rawId = _str(f['fid']);
          final pickCode = _str(f['pc']);
          id = rawId.isEmpty ? '' : (isDirectory || pickCode.isEmpty ? rawId : '$rawId:$pickCode');
          name = _str(f['fn']);
          size = isDirectory ? null : _intOrNull(f['fs']);
          modifiedAt = _firstTimestamp([f['upt'], f['uet'], f['te'], f['tm']]);
          createdAt = _firstTimestamp([f['uppt'], f['tp']]);
      }

      if (id.isNotEmpty &&
          name.isNotEmpty &&
          name != '.' &&
          name != '..' &&
          !name.contains('/') &&
          !name.contains('\\')) {
        items.add(
          _DriveItem(
            id: id,
            name: name,
            isDirectory: isDirectory,
            size: size,
            modifiedAt: modifiedAt,
            createdAt: createdAt,
          ),
        );
      }
    }

    return (items: items, nextCursor: next.isEmpty ? null : next);
  }

  @override
  Future<StorageEntry> stat(String path) async {
    var current = StorageEntry(path: StoragePath.root, name: '', isDirectory: true, id: _mountRootId);
    for (final name in StoragePath.segments(path)) {
      final entries = await list(current.path, parent: current);
      current = entries.firstWhere(
        (e) => e.name == name,
        orElse: () => throw StorageException(StorageErrorKind.notFound, path),
      );
    }
    return current;
  }

  @override
  Future<DirectPlaybackSource> resolveDirectPlayback(StorageEntry entry, {bool forceRefresh = false}) async {
    final file = entry.id != null && entry.size != null ? entry : await stat(entry.path);
    final link = await _withAuthRetry((grant) => _resolveLink(grant, file));
    return DirectPlaybackSource(
      link: link,
      totalSize: file.size!,
      profile: DriveTransferProfile(maxConnections: 1, userAgent: link.headers['User-Agent']),
    );
  }

  Future<StorageLink> _resolveLink(OAuthDriveGrant grant, StorageEntry file) async {
    var linkUrl = '';
    var headers = const <String, String>{};

    switch (grant.provider) {
      case 'onedrive-personal':
        final o = await _api(grant, 'GET', '$_graphApi/items/${Uri.encodeComponent(file.id!)}');
        linkUrl = _str(o['@microsoft.graph.downloadUrl']);

      case 'aliyun':
        final o = await _api(
          grant,
          'POST',
          '$_aliApi/adrive/v1.0/openFile/getDownloadUrl',
          jsonBody: {'drive_id': grant.space, 'file_id': file.id!},
        );
        linkUrl = _str(o['url']);

      case '123':
        final o = await _api(grant, 'GET', '$_pan123Api/v1/file/download_info', query: {'fileId': file.id!});
        linkUrl = _str(_asMap(o['data'])?['downloadUrl']);

      case '115':
        var rawId = file.id!;
        var pickCode = '';
        final sep = rawId.indexOf(':');
        if (sep > 0) {
          pickCode = rawId.substring(sep + 1);
          rawId = rawId.substring(0, sep);
        }
        if (pickCode.isEmpty) {
          final refreshed = await stat(file.path);
          final refreshedId = refreshed.id ?? '';
          final idx = refreshedId.indexOf(':');
          if (idx > 0) {
            rawId = refreshedId.substring(0, idx);
            pickCode = refreshedId.substring(idx + 1);
          }
        }
        if (pickCode.isEmpty) {
          throw const StorageException(StorageErrorKind.notFound, '115 网盘文件缺少提取码');
        }
        final o = await _api(grant, 'POST', '$_pan115Api/ufile/downurl', formBody: {'pick_code': pickCode});
        final data = _asMap(o['data']);
        linkUrl = _str(_asMap(_asMap(data?[rawId])?['url'])?['url']);
        headers = const {'User-Agent': _driveUserAgent};

      case 'baidu':
        final fsId = int.tryParse(file.id!);
        if (fsId == null) {
          throw const StorageException(StorageErrorKind.other, '百度网盘文件标识无效');
        }
        final o = await _api(
          grant,
          'GET',
          '$_baiduApi/xpan/multimedia',
          query: {
            'method': 'filemetas',
            'dlink': '1',
            'fsids': jsonEncode([fsId]),
          },
        );
        final list = _asList(o['list']);
        if (list == null || list.length != 1) {
          throw const StorageException(StorageErrorKind.other, '百度网盘未返回下载地址');
        }
        final dlinkStr = _str(_asMap(list.first)?['dlink']);
        final dlinkUri = Uri.tryParse(dlinkStr);
        if (dlinkUri == null ||
            !_isSecureUri(dlinkUri) ||
            (!allowTestUrls &&
                !_matchesDomain(dlinkUri.host, 'baidu.com') &&
                !_matchesDomain(dlinkUri.host, 'baidupcs.com'))) {
          throw const StorageException(StorageErrorKind.other, '百度网盘下载地址域名无效');
        }
        final signedUri = dlinkUri.replace(
          queryParameters: {...dlinkUri.queryParameters, 'access_token': grant.accessToken},
        );
        final headReq = http.Request('HEAD', signedUri)
          ..followRedirects = false
          ..headers['User-Agent'] = 'pan.baidu.com';
        final http.StreamedResponse headResp;
        try {
          headResp = await _http.send(headReq).timeout(_requestTimeout);
          await headResp.stream.drain<void>();
        } on TimeoutException {
          throw const StorageException(StorageErrorKind.network, '获取百度网盘直链超时');
        } on SocketException catch (e) {
          throw StorageException(StorageErrorKind.network, '无法连接百度网盘下载服务: ${e.message}');
        } on http.ClientException catch (e) {
          throw StorageException(StorageErrorKind.network, '百度网盘直链请求失败: ${e.message}');
        }
        if (headResp.statusCode ~/ 100 != 3) {
          throw const StorageException(StorageErrorKind.other, '百度网盘未返回直链跳转');
        }
        final location = headResp.headers['location'] ?? '';
        final destUri = Uri.tryParse(location);
        if (destUri == null || destUri.queryParameters.containsKey('access_token')) {
          throw const StorageException(StorageErrorKind.other, '百度网盘直链格式无效');
        }
        linkUrl = destUri.toString();
        headers = const {'User-Agent': 'pan.baidu.com'};

      case 'quark-fn':
        final o = await _api(grant, 'POST', '$_quarkApi/open/v1/file/get_download_url', jsonBody: {'fid': file.id!});
        linkUrl = _str(_asMap(o['data'])?['download_url']);
        final urlUri = Uri.tryParse(linkUrl);
        if (urlUri == null ||
            !_isSecureUri(urlUri) ||
            (!allowTestUrls && !_matchesDomain(urlUri.host, 'quark.cn') && !_matchesDomain(urlUri.host, 'uc.cn'))) {
          throw const StorageException(StorageErrorKind.other, '夸克网盘下载地址域名无效');
        }
        headers = {'Cookie': 'x_pan_client_id=${grant.fnClientId}; x_pan_access_token=${grant.accessToken}'};

      case '189':
        final resolved = await pan189ResolveLink(
          httpClient: _http,
          grant: grant,
          fileId: file.id!,
          allowTestUrls: allowTestUrls,
          now: clock.now(),
        );
        linkUrl = resolved.url.toString();
        headers = resolved.headers;

      case 'guangyapan':
        final resolved = await guangyapanResolveLink(httpClient: _http, grant: grant, fileId: file.id!);
        linkUrl = resolved.url.toString();
        headers = resolved.headers;

      case '139':
        final route = await _ensurePan139Host(grant);
        final resolved = await pan139ResolveLink(
          httpClient: _http,
          grant: route.grant,
          personalHost: route.host,
          fileId: file.id!,
          now: clock.now(),
        );
        linkUrl = resolved.url.toString();
        headers = resolved.headers;

      default:
        throw StorageException(StorageErrorKind.unsupported, '不支持的网盘类型: ${grant.provider}');
    }

    final finalUri = Uri.tryParse(linkUrl);
    if (finalUri == null || !_isSecureUri(finalUri)) {
      throw const StorageException(StorageErrorKind.other, '网盘返回了无效的下载地址');
    }
    return StorageLink(finalUri, headers: headers);
  }

  bool _isSecureUri(Uri uri) {
    if (allowTestUrls && uri.scheme == 'http' && (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
      return uri.userInfo.isEmpty;
    }
    return uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;
  }

  static bool _matchesDomain(String host, String suffix) => host == suffix || host.endsWith('.$suffix');

  static Map<String, dynamic>? _asMap(Object? value) =>
      value is Map<String, dynamic> ? value : (value is Map ? value.cast<String, dynamic>() : null);

  static List<dynamic>? _asList(Object? value) => value is List ? value : null;

  static String _str(Object? value) => switch (value) {
    final String s => s,
    final num n => n.toString(),
    _ => '',
  };

  static int _int(Object? value) => switch (value) {
    final int i => i,
    final num n => n.toInt(),
    final String s => int.tryParse(s) ?? 0,
    _ => 0,
  };

  static int? _intOrNull(Object? value) => switch (value) {
    final int i => i,
    final num n => n.toInt(),
    final String s => int.tryParse(s),
    _ => null,
  };

  static int? _nonNegIntOrNull(Object? value) {
    final n = _intOrNull(value);
    return n != null && n >= 0 ? n : null;
  }

  static int? _posIntOrNull(Object? value) {
    final n = _intOrNull(value);
    return n != null && n > 0 ? n : null;
  }

  static int? _firstNonNegInt(List<Object?> candidates) {
    for (final c in candidates) {
      final n = _nonNegIntOrNull(c);
      if (n != null) return n;
    }
    return null;
  }

  static int? _firstPosInt(List<Object?> candidates) {
    for (final c in candidates) {
      final n = _posIntOrNull(c);
      if (n != null) return n;
    }
    return null;
  }

  static DateTime? _parseTimestamp(Object? value) {
    switch (value) {
      case final num n:
        final v = n.toInt();
        if (v <= 0) return null;
        final ms = v < 100000000000 ? v * 1000 : v;
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      case final String s:
        final trimmed = s.trim();
        if (trimmed.isEmpty) return null;
        final numeric = int.tryParse(trimmed);
        if (numeric != null) return _parseTimestamp(numeric);
        return DateTime.tryParse(trimmed);
      default:
        return null;
    }
  }

  static DateTime? _firstTimestamp(List<Object?> candidates) {
    for (final c in candidates) {
      final ts = _parseTimestamp(c);
      if (ts != null) return ts;
    }
    return null;
  }

  @override
  Stream<List<int>> openRead(StorageEntry entry, {int start = 0, int? end}) async* {
    if (entry.size == 0) return;
    final local = await proxy.register(mountId: mount.id, driver: this, entry: entry);
    yield* _reader.read(({required forceRefresh}) async => StorageLink(local), start: start, end: end);
  }

  @override
  Future<void> close() async {
    _closed = true;
    _local.close(force: true);
    if (_ownsHttp) {
      _http.close();
    }
  }
}

class _DriveItem {
  const _DriveItem({
    required this.id,
    required this.name,
    required this.isDirectory,
    this.size,
    this.modifiedAt,
    this.createdAt,
  });

  final String id;
  final String name;
  final bool isDirectory;
  final int? size;
  final DateTime? modifiedAt;
  final DateTime? createdAt;
}
