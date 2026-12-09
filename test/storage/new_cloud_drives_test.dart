import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/library/deterministic_keys.dart';
import 'package:dsplay/storage/drivers/guangyapan_api.dart';
import 'package:dsplay/storage/drivers/oauth_drive_driver.dart';
import 'package:dsplay/storage/drivers/oauth_drive_grant.dart';
import 'package:dsplay/storage/drivers/pan139_api.dart';
import 'package:dsplay/storage/drivers/pan189_api.dart';
import 'package:dsplay/storage/oauth_drive_provider.dart';
import 'package:dsplay/storage/storage_driver.dart';
import 'package:dsplay/storage/storage_mount.dart';
import 'package:dsplay/storage/stream_proxy.dart';

void main() {
  group('OAuthDriveGrant & DeterministicKeys for new cloud drives', () {
    test('round-trips extended grant fields and preserves compatibility with legacy JSON', () {
      const grant = OAuthDriveGrant(
        provider: 'guangyapan',
        subject: 'sub-gy-1',
        label: 'Duck User',
        accessToken: 'at-1',
        refreshToken: 'rt-1',
        expiresAt: 1800000000,
        issuedAt: 1799990000,
        tokenSource: OAuthDriveGrant.tokenSourceDirect,
        clientId: 'cid-1',
        deviceId: '0123456789abcdef0123456789abcdef',
        deviceSign: 'wdi10.0123456789abcdef0123456789abcdef',
        sessionKey: 'sk-1',
        sessionSecret: 'ss-1',
        apiHost: 'https://personal-139.example',
        userDomainId: 'ud-99',
      );
      final parsed = OAuthDriveGrant.tryParseJson(grant.toJsonString());
      expect(parsed, equals(grant));

      final legacy = OAuthDriveGrant.tryParseJson(
        jsonEncode({'provider': '115', 'subject': 'u1', 'label': 'Old', 'access_token': 'acc', 'refresh_token': 'ref'}),
      );
      expect(legacy, isNotNull);
      expect(legacy!.clientId, '');
      expect(legacy.sessionKey, '');
      expect(legacy.apiHost, '');
    });

    test('produces stable deterministic mount IDs for 189, guangyapan, and 139', () {
      const m189 = StorageMount(
        id: '',
        kind: StorageKind.oauthDrive,
        displayName: '天翼云盘',
        config: {MountKeys.driveProvider: '189', MountKeys.driveAccount: '13800000001'},
      );
      const mGy = StorageMount(
        id: '',
        kind: StorageKind.oauthDrive,
        displayName: '光鸭云盘',
        config: {MountKeys.driveProvider: 'guangyapan', MountKeys.driveAccount: 'gy_sub_1'},
      );
      const m139 = StorageMount(
        id: '',
        kind: StorageKind.oauthDrive,
        displayName: '中国移动云盘',
        config: {MountKeys.driveProvider: '139', MountKeys.driveAccount: '13900000001'},
      );

      expect(DeterministicKeys.deterministicSourceId(m189), 'drive_189_13800000001');
      expect(DeterministicKeys.deterministicSourceId(mGy), 'drive_guangyapan_gy_sub_1');
      expect(DeterministicKeys.deterministicSourceId(m139), 'drive_139_13900000001');
      expect(OAuthDriveProvider.pan189.isDesktopOnlyMount, isTrue);
      expect(OAuthDriveProvider.pan189.usesQrLoginAuth, isTrue);
      expect(OAuthDriveProvider.guangyapan.usesDirectWebViewAuth, isTrue);
      expect(OAuthDriveProvider.pan139.usesDirectWebViewAuth, isTrue);
    });
  });

  group('天翼云盘 (189)', () {
    test('signs HMAC-SHA1 and parses timestamps/names accurately', () {
      final date = pan189FormatHttpDate(DateTime.utc(2026, 12, 8, 9, 10, 11));
      expect(date, 'Tue, 08 Dec 2026 09:10:11 GMT');
      final sig = pan189SignHmac(
        sessionSecret: 'secret-abc',
        sessionKey: 'skey-123',
        method: 'GET',
        requestPath: '/listFiles.action',
        dateGmt: date,
      );
      final expected = Hmac(sha1, utf8.encode('secret-abc'))
          .convert(utf8.encode('SessionKey=skey-123&Operate=GET&RequestURI=/listFiles.action&Date=$date'))
          .toString()
          .toUpperCase();
      expect(sig, expected);
      expect(sig, hasLength(40));

      expect(pan189FormatQrDate(DateTime(2026, 1, 2, 3, 4, 5, 67)), '2026-01-0203:04:05.067');
      expect(pan189NormalizeName(r"O\'Brien.mkv"), "O'Brien.mkv");

      expect(pan189ParseTimestamp('2026-08-11 22:37:18'), DateTime.utc(2026, 8, 11, 14, 37, 18));
      expect(pan189ParseTimestamp('Aug 11, 2026,\u202f10:37:18\u00a0PM'), DateTime.utc(2026, 8, 11, 14, 37, 18));
    });

    test('Pan189QrLogin completes full start -> pending -> scanned -> authenticated flow', () async {
      var pollCount = 0;
      final client = MockClient((req) async {
        if (req.url.host == 'cloud.189.cn' && req.url.path == '/api/portal/unifyLoginForPC.action') {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://open.e.189.cn/api/logbox/separate/web/index.html?lt=LT1&reqId=REQ1'},
          );
        }
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/logbox/separate/web/index.html') {
          return http.Response('<html>login</html>', 200);
        }
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/logbox/oauth2/appConf.do') {
          expect(req.headers['REQID'], 'REQ1');
          expect(req.headers['lt'], 'LT1');
          return http.Response(
            jsonEncode({
              'result': '0',
              'data': {'paramId': 'PARAM1'},
            }),
            200,
          );
        }
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/logbox/oauth2/getUUID.do') {
          return http.Response(jsonEncode({'uuid': 'QR-UUID-1', 'encryuuid': 'ENC-1'}), 200);
        }
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/logbox/oauth2/qrcodeLoginState.do') {
          pollCount++;
          expect(req.bodyFields['uuid'], 'QR-UUID-1');
          expect(req.bodyFields['clientType'], '1');
          return switch (pollCount) {
            1 => http.Response(jsonEncode({'status': -106}), 200),
            2 => http.Response(jsonEncode({'status': -11002}), 200),
            _ => http.Response(jsonEncode({'status': 0, 'redirectUrl': 'https://cloud.189.cn/cb?code=abc'}), 200),
          };
        }
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/getSessionForPC.action') {
          expect(req.url.queryParameters['redirectURL'], 'https://cloud.189.cn/cb?code=abc');
          return http.Response(
            jsonEncode({
              'res_code': 0,
              'loginName': '13800001890',
              'accessToken': 'at-189',
              'refreshToken': 'rt-189',
              'sessionKey': 'sk-189',
              'sessionSecret': 'ss-189',
            }),
            200,
          );
        }
        throw StateError('Unexpected 189 QR request: ${req.url}');
      });

      final qr = Pan189QrLogin(httpClient: client, now: () => DateTime.utc(2026, 12, 8, 9), random: Random(7));
      addTearDown(qr.close);

      final ticket = await qr.start();
      expect(ticket.uuid, 'QR-UUID-1');
      expect((await qr.poll(ticket)).status, Pan189QrStatus.pending);
      expect((await qr.poll(ticket)).status, Pan189QrStatus.scanned);
      final done = await qr.poll(ticket);
      expect(done.status, Pan189QrStatus.authenticated);
      expect(done.grant?.provider, '189');
      expect(done.grant?.subject, '13800001890');
      expect(done.grant?.sessionKey, 'sk-189');
      expect(done.grant?.sessionSecret, 'ss-189');
      expect(done.grant?.tokenSource, OAuthDriveGrant.tokenSourceDirect);
    });

    test('OAuthDriveDriver lists -11 root, refreshes expired OpenToken, resolves 302 link, probes quota', () async {
      var listAttempt = 0;
      var rotatedCount = 0;
      OAuthDriveGrant? rotatedGrant;

      final client = MockClient((req) async {
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/listFiles.action') {
          listAttempt++;
          expect(req.url.queryParameters['folderId'], '-11');
          expect(req.headers['Signature'], isNotEmpty);
          if (listAttempt == 1) {
            return http.Response(jsonEncode({'errorCode': 'InvalidSessionKey', 'errorMsg': 'expired'}), 200);
          }
          expect(req.headers['SessionKey'], 'sk-new');
          return http.Response(
            jsonEncode({
              'fileListAO': {
                'count': 2,
                'folderList': [
                  {'id': 9001, 'name': 'Movies', 'lastOpTime': '2026-12-01 12:00:00'},
                ],
                'fileList': [
                  {'id': '7001', 'name': r"It\'s A Test.mkv", 'size': 4096, 'lastOpTime': '2026-12-02 10:00:00'},
                ],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/getSessionForPC.action') {
          final tok = req.url.queryParameters['accessToken'];
          if (tok == 'at-old') {
            return http.Response(jsonEncode({'res_code': 'UserInvalidOpenToken'}), 200);
          }
          expect(tok, 'at-new');
          return http.Response(jsonEncode({'res_code': 0, 'sessionKey': 'sk-new', 'sessionSecret': 'ss-new'}), 200);
        }
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/oauth2/refreshToken.do') {
          expect(req.bodyFields['refreshToken'], 'rt-old');
          return http.Response(
            jsonEncode({'result': 0, 'accessToken': 'at-new', 'refreshToken': 'rt-new', 'expiresIn': 7200}),
            200,
          );
        }
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/getFileDownloadUrl.action') {
          expect(req.url.queryParameters['fileId'], '7001');
          return http.Response(
            jsonEncode({'res_code': 0, 'fileDownloadUrl': 'http://cloud.189.cn/download?a=1&amp;b=2'}),
            200,
          );
        }
        if (req.url.host == 'cloud.189.cn' && req.url.path == '/download') {
          expect(req.url.queryParameters, {'a': '1', 'b': '2'});
          return http.Response('', 302, headers: {'location': 'https://cdn.cloud.189.cn/final.mkv'});
        }
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/portal/getUserSizeInfo.action') {
          return http.Response(
            jsonEncode({
              'res_code': 0,
              'cloudCapacityInfo': {'usedSize': 1024, 'totalSize': 10240},
            }),
            200,
          );
        }
        throw StateError('Unexpected 189 request: ${req.method} ${req.url}');
      });

      final mount = StorageMount(
        id: 'drive_189_13800001890',
        kind: StorageKind.oauthDrive,
        displayName: '天翼云盘',
        config: const {MountKeys.driveProvider: '189', MountKeys.driveAccount: '13800001890'},
        secrets: {
          MountKeys.secretOAuthGrant: const OAuthDriveGrant(
            provider: '189',
            subject: '13800001890',
            label: '13800001890',
            accessToken: 'at-old',
            refreshToken: 'rt-old',
            sessionKey: 'sk-old',
            sessionSecret: 'ss-old',
            tokenSource: OAuthDriveGrant.tokenSourceDirect,
          ).toJsonString(),
        },
      );

      final proxy = StreamProxy();
      addTearDown(proxy.stop);
      final driver = OAuthDriveDriver(
        mount,
        () => null,
        proxy,
        httpClient: client,
        allowTestUrls: true,
        onGrantRotated: (g) {
          rotatedCount++;
          rotatedGrant = g;
        },
      );
      addTearDown(driver.close);

      final entries = await driver.list('/');
      expect(entries, hasLength(2));
      expect(entries[0].isDirectory, isTrue);
      expect(entries[0].name, 'Movies');
      expect(entries[1].name, "It's A Test.mkv");
      expect(entries[1].size, 4096);
      expect(rotatedCount, 1);
      expect(rotatedGrant?.accessToken, 'at-new');
      expect(rotatedGrant?.sessionKey, 'sk-new');

      final playback = await driver.resolveDirectPlayback(entries[1]);
      expect(playback.link.url.toString(), 'https://cdn.cloud.189.cn/final.mkv');

      final snapshot = await driver.probeAccount();
      expect(snapshot.usedBytes, 1024);
      expect(snapshot.totalBytes, 10240);
    });

    test('driver.refreshToken() prefers getSessionForPC.action without calling refreshToken.do', () async {
      var tokenEndpointCalls = 0;
      var sessionCalls = 0;
      final client = MockClient((req) async {
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/oauth2/refreshToken.do') {
          tokenEndpointCalls++;
          return http.Response('{"message":"Too many requests"}', 429);
        }
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/getSessionForPC.action') {
          sessionCalls++;
          expect(req.url.queryParameters['accessToken'], 'at-valid');
          return http.Response(jsonEncode({'res_code': 0, 'sessionKey': 'sk-fresh', 'sessionSecret': 'ss-fresh'}), 200);
        }
        throw StateError('Unexpected 189 call: ${req.url}');
      });

      final mount = StorageMount(
        id: 'drive_189_u1',
        kind: StorageKind.oauthDrive,
        displayName: '天翼云盘',
        config: const {MountKeys.driveProvider: '189', MountKeys.driveAccount: 'u1'},
        secrets: {
          MountKeys.secretOAuthGrant: const OAuthDriveGrant(
            provider: '189',
            subject: 'u1',
            label: 'u1',
            accessToken: 'at-valid',
            refreshToken: 'rt-valid',
            sessionKey: 'sk-old',
            sessionSecret: 'ss-old',
            tokenSource: OAuthDriveGrant.tokenSourceDirect,
          ).toJsonString(),
        },
      );
      final proxy = StreamProxy();
      addTearDown(proxy.stop);
      final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client, allowTestUrls: true);
      addTearDown(driver.close);

      final rotated = await driver.refreshToken();
      expect(sessionCalls, 1);
      expect(tokenEndpointCalls, 0);
      expect(rotated.sessionKey, 'sk-fresh');
      expect(rotated.sessionSecret, 'ss-fresh');
    });

    test('pan189RefreshGrant retries 429 on refreshToken.do and distinguishes 429/503 from unauthorized', () async {
      final waits = <Duration>[];
      var attempt = 0;
      final retryClient = MockClient((req) async {
        if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/getSessionForPC.action') {
          if (req.url.queryParameters['accessToken'] == 'at-expired') {
            return http.Response(jsonEncode({'res_code': 'UserInvalidOpenToken'}), 200);
          }
          return http.Response(jsonEncode({'res_code': 0, 'sessionKey': 'sk-2', 'sessionSecret': 'ss-2'}), 200);
        }
        if (req.url.host == 'open.e.189.cn' && req.url.path == '/api/oauth2/refreshToken.do') {
          attempt++;
          if (attempt <= 2) {
            return http.Response('{"message":"Too many requests"}', 429, headers: {'RateLimit-Reset': '2'});
          }
          return http.Response(
            jsonEncode({'result': 0, 'accessToken': 'at-2', 'refreshToken': 'rt-2', 'expiresIn': 3600}),
            200,
          );
        }
        throw StateError('Unexpected: ${req.url}');
      });

      const baseGrant = OAuthDriveGrant(
        provider: '189',
        subject: 'u1',
        label: 'u1',
        accessToken: 'at-expired',
        refreshToken: 'rt-1',
        sessionKey: 'sk-1',
        sessionSecret: 'ss-1',
        tokenSource: OAuthDriveGrant.tokenSourceDirect,
      );

      final refreshed = await pan189RefreshGrant(
        httpClient: retryClient,
        stale: baseGrant,
        now: DateTime.utc(2026, 12, 8),
        retryDelay: (d) async => waits.add(d),
      );
      expect(attempt, 3);
      expect(waits, [const Duration(seconds: 2), const Duration(seconds: 2)]);
      expect(refreshed.accessToken, 'at-2');
      expect(refreshed.sessionKey, 'sk-2');

      var expiredCalled = false;
      final rateLimitedClient = MockClient((req) async {
        if (req.url.path == '/getSessionForPC.action') {
          return http.Response(jsonEncode({'res_code': 'UserInvalidOpenToken'}), 200);
        }
        return http.Response('{"message":"Too many requests"}', 429);
      });
      await expectLater(
        () => pan189RefreshGrant(httpClient: rateLimitedClient, stale: baseGrant, retryDelay: (_) async {}),
        throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.rateLimited)),
      );

      final mount = StorageMount(
        id: 'drive_189_u1',
        kind: StorageKind.oauthDrive,
        displayName: '天翼云盘',
        config: const {MountKeys.driveProvider: '189', MountKeys.driveAccount: 'u1'},
        secrets: {MountKeys.secretOAuthGrant: baseGrant.toJsonString()},
      );
      final serverDownClient = MockClient((req) async {
        if (req.url.path == '/getSessionForPC.action') {
          return http.Response('unavailable', 503);
        }
        return http.Response('unavailable', 503);
      });
      final proxy = StreamProxy();
      addTearDown(proxy.stop);
      final driver = OAuthDriveDriver(
        mount,
        () => null,
        proxy,
        httpClient: serverDownClient,
        allowTestUrls: true,
        onAuthExpired: () => expiredCalled = true,
      );
      addTearDown(driver.close);
      await expectLater(
        driver.refreshToken,
        throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.network)),
      );
      expect(expiredCalled, isFalse);
    });
  });

  group('光鸭云盘 (guangyapan)', () {
    test('buildGuangyapanGrantFromCapture verifies /v1/user/me and lists/refreshes/resolves', () async {
      var listCalls = 0;
      var refreshed = false;

      final client = MockClient((req) async {
        if (req.url.host == 'account.guangyapan.com' && req.url.path == '/v1/user/me') {
          expect(req.headers['X-Client-Id'], guangyapanDefaultClientId);
          expect(req.headers['Authorization'], 'Bearer gy-at-1');
          return http.Response.bytes(
            utf8.encode(jsonEncode({'sub': 'gy-user-42', 'nickname': '光鸭影迷'})),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.host == 'account.guangyapan.com' && req.url.path == '/v1/auth/token') {
          refreshed = true;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['grant_type'], 'refresh_token');
          expect(body['refresh_token'], 'gy-rt-1');
          return http.Response(
            jsonEncode({'access_token': 'gy-at-2', 'refresh_token': 'gy-rt-2', 'expires_in': 7200}),
            200,
          );
        }
        if (req.url.host == 'api.guangyapan.com' && req.url.path == '/userres/v1/file/get_file_list') {
          listCalls++;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['parentId'], '');
          if (listCalls == 1) {
            return http.Response('{"msg":"unauthorized"}', 401);
          }
          expect(req.headers['Authorization'], 'Bearer gy-at-2');
          return http.Response(
            jsonEncode({
              'code': 0,
              'msg': 'ok',
              'data': {
                'total': 2,
                'list': [
                  {'fileId': 'dir-1', 'fileName': 'Anime', 'resType': 2, 'utime': 1700000000},
                  {'fileId': 'file-1', 'fileName': 'ep01.mp4', 'resType': 1, 'fileSize': 2048, 'utime': 1700000100},
                ],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'api.guangyapan.com' && req.url.path == '/nd.bizuserres.s/v1/get_res_download_url') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['fileId'], 'file-1');
          return http.Response(
            jsonEncode({
              'code': 0,
              'msg': 'ok',
              'data': {'signedURL': 'https://dl.guangyapan.com/ep01.mp4'},
            }),
            200,
          );
        }
        if (req.url.host == 'api.guangyapan.com' && req.url.path == '/nd.bizassets.s/v1/get_assets') {
          return http.Response(
            jsonEncode({
              'code': 0,
              'msg': 'ok',
              'data': {'usedSpaceSize': 5000, 'totalSpaceSize': 200000},
            }),
            200,
          );
        }
        throw StateError('Unexpected guangyapan request: ${req.url}');
      });

      final now = DateTime.utc(2026, 12, 8, 10);
      final grant = await withClock(Clock.fixed(now), () async {
        return buildGuangyapanGrantFromCapture(
          httpClient: client,
          raw: {'access_token': 'gy-at-1', 'refresh_token': 'gy-rt-1', 'expires_in': 7200},
          now: now,
        );
      });
      expect(grant.provider, 'guangyapan');
      expect(grant.subject, 'gy-user-42');
      expect(grant.label, '光鸭影迷');
      expect(grant.deviceId, hasLength(32));

      final mount = StorageMount(
        id: 'drive_guangyapan_gy-user-42',
        kind: StorageKind.oauthDrive,
        displayName: '光鸭云盘',
        config: const {MountKeys.driveProvider: 'guangyapan', MountKeys.driveAccount: 'gy-user-42'},
        secrets: {MountKeys.secretOAuthGrant: grant.toJsonString()},
      );
      final proxy = StreamProxy();
      addTearDown(proxy.stop);
      final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client, allowTestUrls: true);
      addTearDown(driver.close);

      final items = await withClock(Clock.fixed(now), () => driver.list('/'));
      expect(refreshed, isTrue);
      expect(items.map((e) => e.name).toList(), ['Anime', 'ep01.mp4']);
      expect(items[0].isDirectory, isTrue);
      expect(items[1].size, 2048);

      await withClock(Clock.fixed(now), () async {
        final link = await driver.resolveDirectPlayback(items[1]);
        expect(link.link.url.toString(), 'https://dl.guangyapan.com/ep01.mp4');

        final quota = await driver.probeAccount();
        expect(quota.usedBytes, 5000);
        expect(quota.totalBytes, 200000);
      });
    });
  });

  group('中国移动云盘 (139 personal_new)', () {
    test('computes Mcloud-Sign and parses/refreshes Basic Authorization XML', () async {
      final sign = pan139CalSign(bodyJson: '{"fileId":"f1"}', timestamp: '2026-12-08 12:00:00', randStr: 'abc123');
      expect(sign, matches(RegExp(r'^[0-9A-F]{32}$')));

      final expMs = DateTime.utc(2027, 1, 1).millisecondsSinceEpoch;
      final nextExpMs = DateTime.utc(2027, 3, 1).millisecondsSinceEpoch;
      final authRaw = base64.encode(utf8.encode('PC:13912345678:tok1|a|b|$expMs'));
      final parsed = pan139ParseAuthorization('Basic $authRaw');
      expect(parsed.platform, 'PC');
      expect(parsed.account, '13912345678');
      expect(parsed.expirationMs, expMs);

      final client = MockClient((req) async {
        if (req.url.host == 'aas.caiyun.feixin.10086.cn' && req.url.path == '/tellin/authTokenRefresh.do') {
          expect(req.body, contains('<account>13912345678</account>'));
          expect(req.body, contains('<clienttype>656</clienttype>'));
          return http.Response('<root><return>0</return><token>tok2|a|b|$nextExpMs</token></root>', 200);
        }
        throw StateError('Unexpected 139 refresh url: ${req.url}');
      });

      final refreshed = await pan139RefreshGrant(
        httpClient: client,
        stale: OAuthDriveGrant(
          provider: '139',
          subject: '13912345678',
          label: '139****5678',
          accessToken: authRaw,
          refreshToken: authRaw,
          expiresAt: expMs ~/ 1000,
        ),
        now: DateTime.utc(2026, 12, 25),
      );
      expect(refreshed.expiresAt, nextExpMs ~/ 1000);
      expect(pan139ParseAuthorization(refreshed.accessToken).tokenPart, 'tok2|a|b|$nextExpMs');

      await expectLater(
        () => pan139RefreshGrant(httpClient: client, stale: refreshed, now: DateTime.utc(2027, 4, 1)),
        throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
      );
    });

    test('buildPan139GrantFromCapture + OAuthDriveDriver list/link/quota', () async {
      final expMs = DateTime.utc(2027, 6, 1).millisecondsSinceEpoch;
      final authRaw = base64.encode(utf8.encode('PC:13988887777:tok|x|y|$expMs'));

      final client = MockClient((req) async {
        if (req.url.host == 'user-njs.yun.139.com' && req.url.path == '/user/route/qryRoutePolicy') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'routePolicyList': [
                  {'modName': 'personal', 'httpsUrl': 'https://personal-nj.yun.139.com/'},
                ],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'personal-nj.yun.139.com' && req.url.path == '/file/list') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['parentFileId'], '/');
          final cursor = (body['pageInfo'] as Map<String, dynamic>)['pageCursor'];
          if (cursor == '') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'nextPageCursor': 'c2',
                  'items': [
                    {
                      'fileId': 'f-dir',
                      'name': 'Series',
                      'type': 'folder',
                      'updatedAt': '2026-12-01T10:00:00.000+08:00',
                    },
                  ],
                },
              }),
              200,
            );
          }
          expect(cursor, 'c2');
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'nextPageCursor': '',
                'items': [
                  {'fileId': 'f-vid', 'name': 'pilot.mkv', 'type': 'file', 'size': 8192},
                ],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'personal-nj.yun.139.com' && req.url.path == '/file/getDownloadUrl') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'cdnSwitch': true,
                'cdnUrl': 'https://cdn.139.example/pilot.mkv',
                'url': 'https://origin.139.example/pilot.mkv',
              },
            }),
            200,
          );
        }
        if (req.url.host == 'user-njs.yun.139.com' && req.url.path == '/user/disk/quota/detail') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['userDomainId'], 'ud-123');
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'diskSize': 100000, 'freeDiskSize': 65000},
            }),
            200,
          );
        }
        throw StateError('Unexpected 139 request: ${req.url}');
      });

      final now = DateTime.utc(2026, 12, 8);
      final grant = await buildPan139GrantFromCapture(
        httpClient: client,
        raw: {'authorization': 'Basic $authRaw', 'user_domain_id': 'ud-123'},
        now: now,
      );
      expect(grant.subject, '13988887777');
      expect(grant.label, '139****7777');
      expect(grant.apiHost, 'https://personal-nj.yun.139.com');
      expect(grant.userDomainId, 'ud-123');

      final mount = StorageMount(
        id: 'drive_139_13988887777',
        kind: StorageKind.oauthDrive,
        displayName: '中国移动云盘',
        config: const {MountKeys.driveProvider: '139', MountKeys.driveAccount: '13988887777'},
        secrets: {MountKeys.secretOAuthGrant: grant.toJsonString()},
      );
      final proxy = StreamProxy();
      addTearDown(proxy.stop);
      final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client, allowTestUrls: true);
      addTearDown(driver.close);

      final items = await withClock(Clock.fixed(now), () => driver.list('/'));
      expect(items.map((e) => e.name).toList(), ['Series', 'pilot.mkv']);
      expect(items[0].isDirectory, isTrue);
      expect(items[1].size, 8192);

      final link = await driver.resolveDirectPlayback(items[1]);
      expect(link.link.url.toString(), 'https://cdn.139.example/pilot.mkv');

      final quota = await driver.probeAccount();
      expect(quota.usedBytes, 35000);
      expect(quota.totalBytes, 100000);
    });
  });
}
