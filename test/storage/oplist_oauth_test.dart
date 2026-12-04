import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ttplay/storage/drivers/oauth_drive_grant.dart';
import 'package:ttplay/storage/drivers/oplist_oauth.dart';
import 'package:ttplay/storage/oauth_drive_provider.dart';
import 'package:ttplay/storage/storage_driver.dart';

String _makeJwt({required int exp, int? iat}) {
  final header = base64Url.encode(utf8.encode('{"alg":"RS256","typ":"JWT"}')).replaceAll('=', '');
  final payloadMap = <String, Object?>{'exp': exp, 'iat': ?iat};
  final payload = base64Url.encode(utf8.encode(jsonEncode(payloadMap))).replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  test('OpenList URL builders produce expected paths and queries', () {
    final spec = oplistSpecFor(OAuthDriveProvider.aliyun)!;
    expect(buildOplistBootstrapUri('https://api.oplist.org/').toString(), 'https://api.oplist.org/?__ttplay_auth=1');
    expect(
      buildOplistRequestsPath(spec),
      '/alicloud/requests?driver_txt=alicloud_go&server_use=true&client_uid=&client_key=',
    );
    expect(
      buildOplistRenewUri('https://api.oplist.org/', spec, 'ref-123').toString(),
      'https://api.oplist.org/alicloud/renewapi?refresh_ui=ref-123&server_use=true&driver_txt=alicloud_go&client_uid=&client_key=',
    );
  });

  test('tryExtractOplistCallbackFragment only accepts exact origin root with non-empty hash', () {
    const origin = 'https://api.oplist.org';
    expect(tryExtractOplistCallbackFragment('https://api.oplist.org/#abc123', origin), 'abc123');
    expect(tryExtractOplistCallbackFragment('https://api.oplist.org/index.html#abc123', origin), 'abc123');
    expect(tryExtractOplistCallbackFragment('https://api.oplist.org/alicloud/callback?code=xyz', origin), isNull);
    expect(tryExtractOplistCallbackFragment('https://api.oplist.org/?__ttplay_auth=1', origin), isNull);
    expect(tryExtractOplistCallbackFragment('https://api.oplist.org/#', origin), isNull);
    expect(tryExtractOplistCallbackFragment('https://evil.api.oplist.org/#abc123', origin), isNull);
    expect(tryExtractOplistCallbackFragment('http://api.oplist.org/#abc123', origin), isNull);
  });

  test('parseOplistCallbackFragment decodes base64 JSON and surfaces errors', () {
    final payload = {'access_token': 'ali-access', 'refresh_token': 'ali-refresh', 'expires_in': 7200};
    final encoded = base64.encode(utf8.encode(jsonEncode(payload)));
    final parsed = parseOplistCallbackFragment('#$encoded');
    expect(parsed.accessToken, 'ali-access');
    expect(parsed.refreshToken, 'ali-refresh');
    expect(parsed.expiresIn, 7200);

    final errEncoded = base64.encode(utf8.encode(jsonEncode({'message_err': '授权已拒绝'})));
    expect(() => parseOplistCallbackFragment(errEncoded), throwsA(isA<StateError>()));

    final missingTokenEncoded = base64.encode(utf8.encode(jsonEncode({'refresh_token': 'only-refresh'})));
    expect(() => parseOplistCallbackFragment(missingTokenEncoded), throwsFormatException);

    expect(() => parseOplistCallbackFragment('!!!not-base64!!!'), throwsFormatException);
  });

  test('parseJwtTimestamps reads exp and iat safely', () {
    final jwt = _makeJwt(exp: 1700007200, iat: 1700000000);
    expect(parseJwtTimestamps(jwt), (expiresAt: 1700007200, issuedAt: 1700000000));
    expect(parseJwtTimestamps('not-a-jwt'), (expiresAt: 0, issuedAt: 0));
  });

  test('fetchAliyunIdentityAndBuildGrant queries getDriveInfo and builds oplist grant', () async {
    final now = DateTime.utc(2026, 12, 4, 10, 0, 0);
    final exp = now.millisecondsSinceEpoch ~/ 1000 + 7200;
    final iat = now.millisecondsSinceEpoch ~/ 1000;
    final jwt = _makeJwt(exp: exp, iat: iat);

    final client = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.toString(), 'https://openapi.alipan.com/adrive/v1.0/user/getDriveInfo');
      expect(req.headers['Authorization'], 'Bearer $jwt');
      return http.Response(
        jsonEncode({'user_id': 'ali-uid-1', 'name': '张三的云盘', 'default_drive_id': 'drive-default-1'}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final grant = await fetchAliyunIdentityAndBuildGrant(
      httpClient: client,
      tokens: OplistCallbackPayload(accessToken: jwt, refreshToken: 'ali-refresh-1'),
      origin: 'https://api.oplist.org/',
      driverTxt: 'alicloud_go',
      now: now,
    );

    expect(grant.provider, 'aliyun');
    expect(grant.subject, 'ali-uid-1');
    expect(grant.label, '张三的云盘');
    expect(grant.space, 'drive-default-1');
    expect(grant.accessToken, jwt);
    expect(grant.refreshToken, 'ali-refresh-1');
    expect(grant.expiresAt, exp);
    expect(grant.issuedAt, iat);
    expect(grant.tokenSource, OAuthDriveGrant.tokenSourceOplist);
    expect(grant.oplistDriver, 'alicloud_go');
    expect(grant.oplistOrigin, 'https://api.oplist.org');

    final missingDriveClient = MockClient(
      (_) async => http.Response(jsonEncode({'user_id': 'ali-uid-1', 'name': 'NoDrive'}), 200),
    );
    await expectLater(
      fetchAliyunIdentityAndBuildGrant(
        httpClient: missingDriveClient,
        tokens: const OplistCallbackPayload(accessToken: 't', refreshToken: 'r'),
        origin: 'https://api.oplist.org',
        driverTxt: 'alicloud_go',
        now: now,
      ),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.other)),
    );

    final unauthClient = MockClient((_) async => http.Response('{"code":"AccessTokenInvalid"}', 401));
    await expectLater(
      fetchAliyunIdentityAndBuildGrant(
        httpClient: unauthClient,
        tokens: const OplistCallbackPayload(accessToken: 'bad', refreshToken: 'r'),
        origin: 'https://api.oplist.org',
        driverTxt: 'alicloud_go',
        now: now,
      ),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
    );
  });

  test('refreshOplistGrant handles rotation, invalid refresh token, outages, and rate limits', () async {
    final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
    final nowUnix = now.millisecondsSinceEpoch ~/ 1000;
    final nextJwt = _makeJwt(exp: nowUnix + 7200, iat: nowUnix);

    const stale = OAuthDriveGrant(
      provider: 'aliyun',
      subject: 'ali-1',
      label: 'Aliyun',
      accessToken: 'old-acc',
      refreshToken: 'old-ref',
      space: 'drv-1',
      tokenSource: OAuthDriveGrant.tokenSourceOplist,
      oplistDriver: 'alicloud_go',
      oplistOrigin: 'https://api.oplist.org',
    );

    final okClient = MockClient((req) async {
      expect(
        req.url.toString(),
        'https://api.oplist.org/alicloud/renewapi?refresh_ui=old-ref&server_use=true&driver_txt=alicloud_go&client_uid=&client_key=',
      );
      return http.Response(jsonEncode({'access_token': nextJwt}), 200);
    });
    final rotated = await refreshOplistGrant(httpClient: okClient, stale: stale, now: now);
    expect(rotated.accessToken, nextJwt);
    expect(rotated.refreshToken, 'old-ref');
    expect(rotated.expiresAt, nowUnix + 7200);
    expect(rotated.issuedAt, nowUnix);
    expect(rotated.space, 'drv-1');

    final expiredClient = MockClient(
      (_) async => http.Response(jsonEncode({'text': 'RefreshTokenExpired: refresh_token expired'}), 500),
    );
    await expectLater(
      refreshOplistGrant(httpClient: expiredClient, stale: stale, now: now),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
    );

    final outageClient = MockClient((_) async => http.Response('Bad Gateway', 503));
    await expectLater(
      refreshOplistGrant(httpClient: outageClient, stale: stale, now: now),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.network)),
    );

    final rateLimitClient = MockClient((_) async => http.Response('Too Many Requests', 429));
    await expectLater(
      refreshOplistGrant(httpClient: rateLimitClient, stale: stale, now: now),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.rateLimited)),
    );
  });

  test('URL builders and specs cover 115, 123, OneDrive, and Baidu (with secret_key)', () {
    final cases = <({OAuthDriveProvider provider, String reqPath, String renewUrl})>[
      (
        provider: OAuthDriveProvider.pan115,
        reqPath: '/115cloud/requests?driver_txt=115cloud_go&server_use=true&client_uid=&client_key=',
        renewUrl:
            'https://api.oplist.org/115cloud/renewapi?refresh_ui=r115&server_use=true&driver_txt=115cloud_go&client_uid=&client_key=',
      ),
      (
        provider: OAuthDriveProvider.pan123,
        reqPath: '/123cloud/requests?driver_txt=123cloud_oa&server_use=true&client_uid=&client_key=',
        renewUrl:
            'https://api.oplist.org/123cloud/renewapi?refresh_ui=r123&server_use=true&driver_txt=123cloud_oa&client_uid=&client_key=',
      ),
      (
        provider: OAuthDriveProvider.oneDrivePersonal,
        reqPath: '/onedrive/requests?driver_txt=onedrive_go&server_use=true&client_uid=&client_key=',
        renewUrl:
            'https://api.oplist.org/onedrive/renewapi?refresh_ui=rod&server_use=true&driver_txt=onedrive_go&client_uid=&client_key=',
      ),
      (
        provider: OAuthDriveProvider.baidu,
        reqPath: '/baiduyun/requests?driver_txt=baiduyun_go&server_use=true&client_uid=&client_key=&secret_key=',
        renewUrl:
            'https://api.oplist.org/baiduyun/renewapi?refresh_ui=rbd&server_use=true&driver_txt=baiduyun_go&client_uid=&client_key=&secret_key=',
      ),
    ];

    final refs = {
      OAuthDriveProvider.pan115: 'r115',
      OAuthDriveProvider.pan123: 'r123',
      OAuthDriveProvider.oneDrivePersonal: 'rod',
      OAuthDriveProvider.baidu: 'rbd',
    };

    for (final tc in cases) {
      final spec = oplistSpecFor(tc.provider)!;
      expect(buildOplistRequestsPath(spec), tc.reqPath);
      expect(buildOplistRenewUri('https://api.oplist.org', spec, refs[tc.provider]!).toString(), tc.renewUrl);
    }
  });

  test('fetchOplistIdentityAndBuildGrant supports 115, 123, OneDrive, and Baidu and surfaces errors', () async {
    final now = DateTime.utc(2026, 12, 4, 15, 0, 0);
    final nowUnix = now.millisecondsSinceEpoch ~/ 1000;
    const utf8Json = {'content-type': 'application/json; charset=utf-8'};

    // 115
    final client115 = MockClient((req) async {
      expect(req.method, 'GET');
      expect(req.url.toString(), 'https://proapi.115.com/open/user/info');
      expect(req.headers['Authorization'], 'Bearer acc-115');
      expect(req.headers['User-Agent'], 'TTPlay/1.0');
      return http.Response(
        jsonEncode({
          'state': true,
          'data': {'user_id': 115001, 'user_name': '115用户'},
        }),
        200,
        headers: utf8Json,
      );
    });
    final g115 = await fetchOplistIdentityAndBuildGrant(
      httpClient: client115,
      spec: oplistSpecFor(OAuthDriveProvider.pan115)!,
      tokens: const OplistCallbackPayload(accessToken: 'acc-115', refreshToken: 'ref-115', expiresIn: 7200),
      origin: 'https://api.oplist.org',
      now: now,
    );
    expect(g115.provider, '115');
    expect(g115.subject, '115001');
    expect(g115.label, '115用户');
    expect(g115.expiresAt, nowUnix + 7200);
    expect(g115.oplistDriver, '115cloud_go');

    final err115 = MockClient((_) async => http.Response(jsonEncode({'state': false, 'code': 40101001}), 200));
    await expectLater(
      fetchOplistIdentityAndBuildGrant(
        httpClient: err115,
        spec: oplistSpecFor(OAuthDriveProvider.pan115)!,
        tokens: const OplistCallbackPayload(accessToken: 'bad', refreshToken: 'r'),
        origin: 'https://api.oplist.org',
        now: now,
      ),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
    );

    // 123
    final client123 = MockClient((req) async {
      expect(req.method, 'GET');
      expect(req.url.toString(), 'https://open-api.123pan.com/api/v1/user/info');
      expect(req.headers['Authorization'], 'Bearer acc-123');
      expect(req.headers['Platform'], 'open_platform');
      return http.Response(
        jsonEncode({
          'code': 0,
          'data': {'uid': 123001, 'nickname': '123用户'},
        }),
        200,
        headers: utf8Json,
      );
    });
    final g123 = await fetchOplistIdentityAndBuildGrant(
      httpClient: client123,
      spec: oplistSpecFor(OAuthDriveProvider.pan123)!,
      tokens: const OplistCallbackPayload(accessToken: 'acc-123', refreshToken: 'ref-123'),
      origin: 'https://api.oplist.org',
      now: now,
    );
    expect(g123.provider, '123');
    expect(g123.subject, '123001');
    expect(g123.label, '123用户');
    expect(g123.oplistDriver, '123cloud_oa');

    final err123 = MockClient((_) async => http.Response(jsonEncode({'code': 401, 'message': 'unauthorized'}), 200));
    await expectLater(
      fetchOplistIdentityAndBuildGrant(
        httpClient: err123,
        spec: oplistSpecFor(OAuthDriveProvider.pan123)!,
        tokens: const OplistCallbackPayload(accessToken: 'bad', refreshToken: 'r'),
        origin: 'https://api.oplist.org',
        now: now,
      ),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
    );

    // OneDrive
    final clientOd = MockClient((req) async {
      expect(req.method, 'GET');
      expect(req.url.toString(), 'https://graph.microsoft.com/v1.0/me/drive');
      expect(req.headers['Authorization'], 'Bearer acc-od');
      return http.Response(
        jsonEncode({
          'id': 'od-drv-1',
          'owner': {
            'user': {'displayName': 'MS User'},
          },
        }),
        200,
        headers: utf8Json,
      );
    });
    final gOd = await fetchOplistIdentityAndBuildGrant(
      httpClient: clientOd,
      spec: oplistSpecFor(OAuthDriveProvider.oneDrivePersonal)!,
      tokens: const OplistCallbackPayload(accessToken: 'acc-od', refreshToken: 'ref-od', expiresIn: 3600),
      origin: 'https://api.oplist.org',
      now: now,
    );
    expect(gOd.provider, 'onedrive-personal');
    expect(gOd.subject, 'od-drv-1');
    expect(gOd.label, 'MS User');
    expect(gOd.oplistDriver, 'onedrive_go');

    // Baidu
    final clientBd = MockClient((req) async {
      expect(req.method, 'GET');
      expect(req.headers.containsKey('Authorization'), isFalse);
      expect(req.url.toString(), 'https://pan.baidu.com/rest/2.0/xpan/nas?method=uinfo&access_token=acc-bd');
      return http.Response(jsonEncode({'errno': 0, 'uk': 998877, 'netdisk_name': '百度用户'}), 200, headers: utf8Json);
    });
    final gBd = await fetchOplistIdentityAndBuildGrant(
      httpClient: clientBd,
      spec: oplistSpecFor(OAuthDriveProvider.baidu)!,
      tokens: const OplistCallbackPayload(accessToken: 'acc-bd', refreshToken: 'ref-bd'),
      origin: 'https://api.oplist.org',
      now: now,
    );
    expect(gBd.provider, 'baidu');
    expect(gBd.subject, '998877');
    expect(gBd.label, '百度用户');
    expect(gBd.oplistDriver, 'baiduyun_go');

    final errBd = MockClient((_) async => http.Response(jsonEncode({'errno': 111}), 200));
    await expectLater(
      fetchOplistIdentityAndBuildGrant(
        httpClient: errBd,
        spec: oplistSpecFor(OAuthDriveProvider.baidu)!,
        tokens: const OplistCallbackPayload(accessToken: 'bad', refreshToken: 'r'),
        origin: 'https://api.oplist.org',
        now: now,
      ),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
    );
  });

  test('refreshOplistGrant refreshes 115, 123, OneDrive, and Baidu via renewapi', () async {
    final now = DateTime.utc(2026, 12, 4, 16, 0, 0);
    final specs = [
      (provider: '115', driver: '115cloud_go', path: '/115cloud/renewapi', secretKey: false),
      (provider: '123', driver: '123cloud_oa', path: '/123cloud/renewapi', secretKey: false),
      (provider: 'onedrive-personal', driver: 'onedrive_go', path: '/onedrive/renewapi', secretKey: false),
      (provider: 'baidu', driver: 'baiduyun_go', path: '/baiduyun/renewapi', secretKey: true),
    ];

    for (final tc in specs) {
      final stale = OAuthDriveGrant(
        provider: tc.provider,
        subject: 'sub-1',
        label: 'Label',
        accessToken: 'acc-1',
        refreshToken: 'ref-1',
        tokenSource: OAuthDriveGrant.tokenSourceOplist,
        oplistDriver: tc.driver,
        oplistOrigin: 'https://api.oplist.org',
      );
      final client = MockClient((req) async {
        expect(req.url.path, tc.path);
        expect(req.url.queryParameters['refresh_ui'], 'ref-1');
        expect(req.url.queryParameters['driver_txt'], tc.driver);
        expect(req.url.queryParameters.containsKey('secret_key'), tc.secretKey);
        return http.Response(
          jsonEncode({'access_token': 'acc-2-${tc.provider}', 'refresh_token': 'ref-2-${tc.provider}'}),
          200,
        );
      });
      final rotated = await refreshOplistGrant(httpClient: client, stale: stale, now: now);
      expect(rotated.accessToken, 'acc-2-${tc.provider}');
      expect(rotated.refreshToken, 'ref-2-${tc.provider}');
    }
  });
}
