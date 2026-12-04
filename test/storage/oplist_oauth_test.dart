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
}
