import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/library_cloud/cloud_api_client.dart';
import 'package:dsplay/storage/drivers/oauth_drive_driver.dart';
import 'package:dsplay/storage/drivers/oauth_drive_grant.dart';
import 'package:dsplay/storage/storage_driver.dart';
import 'package:dsplay/storage/storage_mount.dart';
import 'package:dsplay/storage/stream_proxy.dart';

void main() {
  test('all 6 OAuth drive providers list pages, map IDs, resolve links, and list root fids', () async {
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final cases =
        <
          ({
            String provider,
            String space,
            String fnClientId,
            String fnSignKey,
            String listPath,
            Map<String, dynamic> listPage1,
            Map<String, dynamic>? listPage2,
            String linkPath,
            Map<String, dynamic> linkBody,
            String wantUrl,
            String? wantHeaderKey,
            String? wantHeaderContains,
            String wantRootFid,
          })
        >[
          (
            provider: 'quark-fn',
            space: '',
            fnClientId: 'fn-client',
            fnSignKey: 'fn-secret',
            listPath: '/open/v1/file/list',
            listPage1: {
              'data': {
                'file_list': [
                  {'fid': 'folder-1', 'filename': 'Movies', 'file_type': '0'},
                ],
                'next_query_cursor': {'token': 'cursor-2'},
                'last_page': false,
              },
            },
            listPage2: {
              'data': {
                'file_list': [
                  {'fid': 'file-77', 'filename': 'film.mp4', 'file_type': '1', 'size': 4096},
                ],
                'last_page': true,
              },
            },
            linkPath: '/open/v1/file/get_download_url',
            linkBody: {
              'data': {'download_url': 'https://dl.quark.cn/movie.mp4'},
            },
            wantUrl: 'https://dl.quark.cn/movie.mp4',
            wantHeaderKey: 'Cookie',
            wantHeaderContains: 'x_pan_client_id=fn-client; x_pan_access_token=access-1',
            wantRootFid: 'folder-1',
          ),
          (
            provider: '115',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/open/ufile/files',
            listPage1: {
              'count': 2,
              'data': [
                {'fid': '4', 'fn': 'Movies', 'fc': '0'},
                {'fid': '77', 'fn': 'film.mp4', 'fc': '1', 'pc': 'pick-77', 'fs': '4096'},
              ],
            },
            listPage2: null,
            linkPath: '/open/ufile/downurl',
            linkBody: {
              'data': {
                '77': {
                  'url': {'url': 'https://cdn.115.com/film.mp4'},
                },
              },
            },
            wantUrl: 'https://cdn.115.com/film.mp4',
            wantHeaderKey: 'User-Agent',
            wantHeaderContains: 'DSplay/1.0',
            wantRootFid: '4',
          ),
          (
            provider: '123',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/api/v2/file/list',
            listPage1: {
              'code': 0,
              'data': {
                'lastFileId': -1,
                'fileList': [
                  {'fileId': 4, 'filename': 'Movies', 'type': 1},
                  {'fileId': 77, 'filename': 'film.mp4', 'type': 0, 'size': 4096},
                ],
              },
            },
            listPage2: null,
            linkPath: '/api/v1/file/download_info',
            linkBody: {
              'data': {'downloadUrl': 'https://cdn.123pan.com/film.mp4'},
            },
            wantUrl: 'https://cdn.123pan.com/film.mp4',
            wantHeaderKey: null,
            wantHeaderContains: null,
            wantRootFid: '4',
          ),
          (
            provider: 'onedrive-personal',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/v1.0/me/drive/root/children',
            listPage1: {
              'value': [
                {'id': '4', 'name': 'Movies', 'folder': {}},
                {'id': '77', 'name': 'film.mp4', 'size': 4096},
              ],
            },
            listPage2: null,
            linkPath: '/v1.0/me/drive/items/77',
            linkBody: {'@microsoft.graph.downloadUrl': 'https://onedrive.live.com/film.mp4'},
            wantUrl: 'https://onedrive.live.com/film.mp4',
            wantHeaderKey: null,
            wantHeaderContains: null,
            wantRootFid: '4',
          ),
          (
            provider: 'aliyun',
            space: 'space-1',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/adrive/v1.0/openFile/list',
            listPage1: {
              'items': [
                {'file_id': '4', 'name': 'Movies', 'type': 'folder'},
                {'file_id': '77', 'name': 'film.mp4', 'type': 'file', 'size': 4096},
              ],
            },
            listPage2: null,
            linkPath: '/adrive/v1.0/openFile/getDownloadUrl',
            linkBody: {'url': 'https://cn-beijing.data.aliyundrive.net/film.mp4'},
            wantUrl: 'https://cn-beijing.data.aliyundrive.net/film.mp4',
            wantHeaderKey: null,
            wantHeaderContains: null,
            wantRootFid: '4',
          ),
          (
            provider: 'baidu',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/rest/2.0/xpan/file',
            listPage1: {
              'list': [
                {'fs_id': 4, 'path': '/Movies', 'server_filename': 'Movies', 'isdir': 1},
                {'fs_id': 77, 'server_filename': 'film.mp4', 'isdir': 0, 'size': 4096},
              ],
            },
            listPage2: null,
            linkPath: '/rest/2.0/xpan/multimedia',
            linkBody: {
              'list': [
                {'dlink': 'https://d.pcs.baidu.com/getfile?fid=77'},
              ],
            },
            wantUrl: 'https://cdn.baidupcs.com/direct/film.mp4',
            wantHeaderKey: 'User-Agent',
            wantHeaderContains: 'pan.baidu.com',
            wantRootFid: '/Movies',
          ),
        ];

    for (final tc in cases) {
      final proxy = StreamProxy();
      final client = MockClient((req) async {
        if (req.url.path == tc.listPath) {
          if (tc.provider == 'quark-fn') {
            expect(req.headers['x-pan-client-id'], 'fn-client');
            expect(req.headers['x-pan-token'], isNotEmpty);
            expect(req.url.queryParameters['access_token'], 'access-1');
            final payload = jsonDecode(req.body) as Map<String, dynamic>;
            if (payload.containsKey('query_cursor') && tc.listPage2 != null) {
              return http.Response(jsonEncode(tc.listPage2), 200);
            }
          }
          if (tc.provider == '123') {
            expect(req.headers['Platform'], 'open_platform');
          }
          if (tc.provider == '115') {
            expect(req.headers['User-Agent'], 'DSplay/1.0');
          }
          return http.Response(jsonEncode(tc.listPage1), 200);
        }
        if (req.url.path == tc.linkPath) {
          if (tc.provider == '115') {
            expect(req.bodyFields['pick_code'], 'pick-77');
          }
          return http.Response(jsonEncode(tc.linkBody), 200);
        }
        if (tc.provider == 'baidu' && req.url.path == '/getfile') {
          expect(req.method, 'HEAD');
          expect(req.url.queryParameters['access_token'], 'access-1');
          return http.Response('', 302, headers: {'location': tc.wantUrl});
        }
        throw StateError('Unexpected ${tc.provider} request: ${req.method} ${req.url}');
      });

      final grant = OAuthDriveGrant(
        provider: tc.provider,
        subject: 'user-1',
        label: 'Test',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        expiresAt: nowUnix,
        space: tc.space,
        fnClientId: tc.fnClientId,
        fnSignKey: tc.fnSignKey,
      );
      final mount = StorageMount(
        id: 'm-${tc.provider}',
        kind: StorageKind.oauthDrive,
        displayName: tc.provider,
        config: {MountKeys.driveProvider: tc.provider, MountKeys.driveAccount: 'user-1', MountKeys.driveRoot: 'root'},
        secrets: {MountKeys.secretOAuthGrant: grant.toJsonString()},
      );
      final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client);

      final entries = await driver.list('/');
      expect(entries, hasLength(2), reason: tc.provider);
      expect(entries.first.isDirectory, isTrue);
      final file = entries.last;
      expect(file.name, 'film.mp4');
      expect(file.size, 4096);

      final playback = await driver.resolveDirectPlayback(file);
      expect(playback.link.url.toString(), tc.wantUrl, reason: tc.provider);
      if (tc.wantHeaderKey != null) {
        expect(playback.link.headers[tc.wantHeaderKey], tc.wantHeaderContains, reason: tc.provider);
      }

      await driver.close();
      await proxy.stop();
    }
  });

  test('Quark FN refreshes directly via Feiniu gateway and notifies onGrantRotated', () async {
    final rotatedGrants = <OAuthDriveGrant>[];
    final proxy = StreamProxy();
    addTearDown(proxy.stop);

    final client = MockClient((req) async {
      if (req.url.toString() == 'https://oauth.fnnas.com/api/v1/oauth/refreshToken') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['refreshToken'], 'refresh-old');
        return http.Response(
          jsonEncode({
            'code': 0,
            'data': {
              'tokenInfo': {'accessToken': 'access-new', 'refreshToken': 'refresh-new', 'expiresIn': 3600},
            },
          }),
          200,
        );
      }
      if (req.url.path == '/open/v1/file/list') {
        expect(req.url.queryParameters['access_token'], 'access-new');
        return http.Response(
          jsonEncode({
            'data': {'file_list': <dynamic>[], 'last_page': true},
          }),
          200,
        );
      }
      throw StateError('Unexpected: ${req.url}');
    });

    final expiredGrant = OAuthDriveGrant(
      provider: 'quark-fn',
      subject: 'sub-1',
      label: '老傅',
      accessToken: 'access-old',
      refreshToken: 'refresh-old',
      expiresAt: 1,
      fnClientId: 'fn-id',
      fnSignKey: 'fn-key',
    );
    final mount = StorageMount(
      id: 'm1',
      kind: StorageKind.oauthDrive,
      displayName: '夸克',
      config: const {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: 'sub-1', MountKeys.driveRoot: 'root'},
      secrets: {MountKeys.secretOAuthGrant: expiredGrant.toJsonString()},
    );
    final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client, onGrantRotated: rotatedGrants.add);
    addTearDown(driver.close);

    await driver.check();
    expect(rotatedGrants, hasLength(1));
    expect(rotatedGrants.single.accessToken, 'access-new');
    expect(rotatedGrants.single.refreshToken, 'refresh-new');
    expect(rotatedGrants.single.fnClientId, 'fn-id');
    expect(rotatedGrants.single.fnSignKey, 'fn-key');
  });

  test('non-FN refresh uses DSplay stateless /refresh relay and recovers from conflict via syncLatestGrant', () async {
    final proxy = StreamProxy();
    addTearDown(proxy.stop);
    final apiClient = CloudApiClient(
      baseUrl: 'https://dsplay.example',
      accessToken: 'viewer',
      httpClient: MockClient((req) async {
        expect(req.url.path, '/api/v1/drive/oauth/115/refresh');
        return http.Response(
          jsonEncode({'code': 'reauthorize', 'message': '请重新授权网盘账号'}),
          409,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final vendorClient = MockClient((req) async {
      if (req.url.path == '/open/ufile/files') {
        expect(req.headers['Authorization'], 'Bearer access-from-other-device');
        return http.Response(jsonEncode({'count': 0, 'data': <dynamic>[]}), 200);
      }
      throw StateError('Unexpected: ${req.url}');
    });

    final staleGrant = OAuthDriveGrant(
      provider: '115',
      subject: 'u115',
      label: '115',
      accessToken: 'access-stale',
      refreshToken: 'refresh-stale',
      expiresAt: clock.now().millisecondsSinceEpoch ~/ 1000 - 10,
    );
    final syncedGrant = staleGrant.copyWith(
      accessToken: 'access-from-other-device',
      refreshToken: 'refresh-from-other-device',
      expiresAt: clock.now().millisecondsSinceEpoch ~/ 1000 + 3600,
    );
    final mount = StorageMount(
      id: 'm115',
      kind: StorageKind.oauthDrive,
      displayName: '115',
      config: const {MountKeys.driveProvider: '115', MountKeys.driveAccount: 'u115', MountKeys.driveRoot: 'root'},
      secrets: {MountKeys.secretOAuthGrant: staleGrant.toJsonString()},
    );

    var syncCalls = 0;
    final driver = OAuthDriveDriver(
      mount,
      () => apiClient,
      proxy,
      httpClient: vendorClient,
      syncLatestGrant: () async {
        syncCalls++;
        return syncedGrant;
      },
    );
    addTearDown(driver.close);

    await driver.check();
    expect(syncCalls, 1);
  });

  test('probeAccount fetches VIP tier and capacity across all 6 OAuth providers', () async {
    final futureExp = clock.now().millisecondsSinceEpoch ~/ 1000 + 7200;
    const utf8Json = {'content-type': 'application/json; charset=utf-8'};

    final cases =
        <
          ({
            String provider,
            Future<http.Response> Function(http.Request req) handler,
            String? wantTier,
            int? wantUsed,
            int? wantTotal,
          })
        >[
          (
            provider: 'quark-fn',
            handler: (req) async {
              expect(req.url.path, '/open/v1/user/info');
              return http.Response(
                jsonEncode({
                  'data': {
                    'user_id': 'u1',
                    'nickname': '老傅',
                    'vip_type': 'SUPER_VIP',
                    'use_capacity': 2048,
                    'total_capacity': 65536,
                  },
                }),
                200,
                headers: utf8Json,
              );
            },
            wantTier: 'SUPER_VIP',
            wantUsed: 2048,
            wantTotal: 65536,
          ),
          (
            provider: '115',
            handler: (req) async {
              expect(req.url.path, '/open/user/info');
              return http.Response(
                jsonEncode({
                  'data': {
                    'user_id': '115u',
                    'vip': 1,
                    'vip_info': {'level_name': '月费VIP'},
                    'rt_space_info': {
                      'all_use': {'size': 1024},
                      'all_total': {'size': 10240},
                    },
                  },
                }),
                200,
                headers: utf8Json,
              );
            },
            wantTier: '月费VIP',
            wantUsed: 1024,
            wantTotal: 10240,
          ),
          (
            provider: '123',
            handler: (req) async {
              expect(req.url.path, '/api/v1/user/info');
              return http.Response(
                jsonEncode({
                  'code': 0,
                  'data': {
                    'uid': 123,
                    'spaceUsed': 4096,
                    'spacePermanent': 20000,
                    'spaceTemp': 5000,
                    'vip': true,
                    'vipInfo': [
                      {'vipLevel': 2, 'vipLabel': '超级会员SVIP'},
                    ],
                  },
                }),
                200,
                headers: utf8Json,
              );
            },
            wantTier: '超级会员SVIP',
            wantUsed: 4096,
            wantTotal: 25000,
          ),
          (
            provider: 'aliyun',
            handler: (req) async {
              if (req.url.path == '/adrive/v1.0/user/getSpaceInfo') {
                return http.Response(
                  jsonEncode({
                    'personal_space_info': {'used_size': 3000, 'total_size': 90000},
                  }),
                  200,
                  headers: utf8Json,
                );
              }
              if (req.url.path == '/business/v1.0/user/getVipInfo') {
                return http.Response(
                  jsonEncode({
                    'identity': 'vip',
                    'personal_rights_info': {'name': '超级会员', 'is_expires': false},
                  }),
                  200,
                  headers: utf8Json,
                );
              }
              throw StateError('Unexpected aliyun path: ${req.url.path}');
            },
            wantTier: '超级会员',
            wantUsed: 3000,
            wantTotal: 90000,
          ),
          (
            provider: 'baidu',
            handler: (req) async {
              if (req.url.path == '/rest/2.0/xpan/nas') {
                return http.Response(jsonEncode({'uk': 1, 'vip_type': 2}), 200, headers: utf8Json);
              }
              if (req.url.path == '/api/quota') {
                return http.Response(jsonEncode({'errno': 0, 'used': 512, 'total': 8192}), 200, headers: utf8Json);
              }
              throw StateError('Unexpected baidu path: ${req.url.path}');
            },
            wantTier: 'SUPER_VIP',
            wantUsed: 512,
            wantTotal: 8192,
          ),
          (
            provider: 'onedrive-personal',
            handler: (req) async {
              expect(req.url.path, '/v1.0/me/drive');
              return http.Response(
                jsonEncode({
                  'id': 'od-1',
                  'quota': {'used': 700, 'total': 7000},
                }),
                200,
                headers: utf8Json,
              );
            },
            wantTier: null,
            wantUsed: 700,
            wantTotal: 7000,
          ),
        ];

    for (final tc in cases) {
      final proxy = StreamProxy();
      final grant = OAuthDriveGrant(
        provider: tc.provider,
        subject: 'sub-1',
        label: 'Tester',
        accessToken: 'acc-1',
        refreshToken: 'ref-1',
        expiresAt: futureExp,
        fnClientId: tc.provider == 'quark-fn' ? 'fn-c' : '',
        fnSignKey: tc.provider == 'quark-fn' ? 'fn-k' : '',
      );
      final mount = StorageMount(
        id: 'm-${tc.provider}',
        kind: StorageKind.oauthDrive,
        displayName: tc.provider,
        config: {MountKeys.driveProvider: tc.provider, MountKeys.driveAccount: 'sub-1'},
        secrets: {MountKeys.secretOAuthGrant: grant.toJsonString()},
      );
      final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: MockClient(tc.handler));
      final snapshot = await driver.probeAccount();
      expect(snapshot.memberTier, tc.wantTier, reason: tc.provider);
      expect(snapshot.usedBytes, tc.wantUsed, reason: tc.provider);
      expect(snapshot.totalBytes, tc.wantTotal, reason: tc.provider);
      await driver.close();
      await proxy.stop();
    }
  });

  test(
    'refreshToken forces refresh even while valid and expired token without refreshToken fails unauthorized',
    () async {
      final proxy = StreamProxy();
      addTearDown(proxy.stop);

      var now = DateTime(2026, 6, 1, 12, 0, 0);
      final rotated = <OAuthDriveGrant>[];
      final validGrant = OAuthDriveGrant(
        provider: 'quark-fn',
        subject: 'sub-r',
        label: '老傅',
        accessToken: 'acc-valid',
        refreshToken: 'ref-valid',
        expiresAt: now.millisecondsSinceEpoch ~/ 1000 + 3600,
        fnClientId: 'fn-id',
        fnSignKey: 'fn-key',
      );
      final mount = StorageMount(
        id: 'm-refresh',
        kind: StorageKind.oauthDrive,
        displayName: 'Quark FN',
        config: const {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: 'sub-r'},
        secrets: {MountKeys.secretOAuthGrant: validGrant.toJsonString()},
      );

      final driver = await withClock(Clock(() => now), () async {
        final d = OAuthDriveDriver(
          mount,
          () => null,
          proxy,
          httpClient: MockClient((req) async {
            if (req.url.toString() == 'https://oauth.fnnas.com/api/v1/oauth/refreshToken') {
              return http.Response(
                jsonEncode({
                  'code': 0,
                  'data': {
                    'tokenInfo': {'accessToken': 'acc-forced', 'refreshToken': 'ref-forced', 'expiresIn': 7200},
                  },
                }),
                200,
              );
            }
            throw StateError('Unexpected: ${req.url}');
          }),
          onGrantRotated: (g) => rotated.add(g),
        );
        final updated = await d.refreshToken();
        expect(updated.accessToken, 'acc-forced');
        expect(updated.refreshToken, 'ref-forced');
        expect(rotated, hasLength(1));
        return d;
      });
      await driver.close();

      // Without refreshToken: 20s before expiry still works, at expiry throws unauthorized + calls onAuthExpired.
      var expiredCallbacks = 0;
      final expUnix = now.millisecondsSinceEpoch ~/ 1000 + 20;
      final noRefreshMount = StorageMount(
        id: 'm-no-ref',
        kind: StorageKind.oauthDrive,
        displayName: 'OneDrive',
        config: const {MountKeys.driveProvider: 'onedrive-personal', MountKeys.driveAccount: 'od-u'},
        secrets: {
          MountKeys.secretOAuthGrant: OAuthDriveGrant(
            provider: 'onedrive-personal',
            subject: 'od-u',
            label: 'OD',
            accessToken: 'acc-no-ref',
            refreshToken: '',
            expiresAt: expUnix,
          ).toJsonString(),
        },
      );
      final noRefDriver = OAuthDriveDriver(
        noRefreshMount,
        () => null,
        proxy,
        httpClient: MockClient((req) async {
          expect(req.url.path, '/v1.0/me/drive');
          return http.Response(
            jsonEncode({
              'id': 'od-u',
              'quota': {'used': 10, 'total': 100},
            }),
            200,
          );
        }),
        onAuthExpired: () => expiredCallbacks++,
      );
      addTearDown(noRefDriver.close);

      await withClock(Clock(() => now), () async {
        final ok = await noRefDriver.probeAccount();
        expect(ok.usedBytes, 10);
        expect(expiredCallbacks, 0);

        now = now.add(const Duration(seconds: 25));
        await expectLater(
          noRefDriver.probeAccount(),
          throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.unauthorized)),
        );
        expect(expiredCallbacks, 1);
      });
    },
  );

  test('proactive auto-refresh triggers when <1 day remains for multi-day tokens without looping short tokens', () async {
    final proxy = StreamProxy();
    addTearDown(proxy.stop);

    final baseTime = DateTime(2026, 7, 1, 12, 0, 0);
    final baseUnix = baseTime.millisecondsSinceEpoch ~/ 1000;

    // 1. 7-day token: 2 days remaining -> does NOT refresh; 23h remaining -> auto refreshes & records issuedAt.
    final sevenDayGrant = OAuthDriveGrant(
      provider: 'quark-fn',
      subject: 'sub-7d',
      label: '老傅',
      accessToken: 'acc-7d',
      refreshToken: 'ref-7d',
      issuedAt: baseUnix,
      expiresAt: baseUnix + 7 * 86400,
      fnClientId: 'fn-id',
      fnSignKey: 'fn-key',
    );
    expect(sevenDayGrant.isExpiringSoon(now: baseTime.add(const Duration(days: 5))), isFalse);
    expect(sevenDayGrant.isExpiringSoon(now: baseTime.add(const Duration(days: 6, hours: 1))), isTrue);

    final nearExpiryNow = baseTime.add(const Duration(days: 6, hours: 1));
    final rotated7d = <OAuthDriveGrant>[];
    final longDriver = await withClock(Clock(() => nearExpiryNow), () async {
      final d = OAuthDriveDriver(
        StorageMount(
          id: 'm-7d',
          kind: StorageKind.oauthDrive,
          displayName: 'Quark 7D',
          config: const {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: 'sub-7d'},
          secrets: {MountKeys.secretOAuthGrant: sevenDayGrant.toJsonString()},
        ),
        () => null,
        proxy,
        httpClient: MockClient((req) async {
          if (req.url.toString() == 'https://oauth.fnnas.com/api/v1/oauth/refreshToken') {
            return http.Response(
              jsonEncode({
                'code': 0,
                'data': {
                  'tokenInfo': {'accessToken': 'acc-7d-new', 'refreshToken': 'ref-7d-new', 'expiresIn': 7 * 86400},
                },
              }),
              200,
            );
          }
          if (req.url.path == '/open/v1/user/info') {
            expect(req.url.queryParameters['access_token'], 'acc-7d-new');
            return http.Response(
              jsonEncode({
                'data': {'user_id': 'sub-7d'},
              }),
              200,
            );
          }
          throw StateError('Unexpected: ${req.url}');
        }),
        onGrantRotated: (g) => rotated7d.add(g),
      );
      await d.probeAccount();
      return d;
    });
    await longDriver.close();
    expect(rotated7d, hasLength(1));
    expect(rotated7d.single.accessToken, 'acc-7d-new');
    expect(rotated7d.single.issuedAt, nearExpiryNow.millisecondsSinceEpoch ~/ 1000);

    // 2. 2-hour short-lived token (e.g. Aliyun/115): 50 min remaining -> no refresh; 8 min remaining -> refreshes.
    final shortGrant = OAuthDriveGrant(
      provider: '115',
      subject: 'u115',
      label: '115',
      accessToken: 'acc-2h',
      refreshToken: 'ref-2h',
      issuedAt: baseUnix,
      expiresAt: baseUnix + 2 * 3600,
    );
    expect(shortGrant.isExpiringSoon(now: baseTime.add(const Duration(minutes: 70))), isFalse);
    expect(shortGrant.isExpiringSoon(now: baseTime.add(const Duration(minutes: 112))), isTrue);

    // Cooldown prevents instant re-refresh right after a token was issued.
    expect(shortGrant.isExpiringSoon(now: baseTime.add(const Duration(seconds: 10))), isFalse);

    // 3. Legacy grant without issuedAt: 12h remaining triggers proactive refresh once; 1h remaining (could be 1h token) waits until 10m.
    final legacy12h = OAuthDriveGrant(
      provider: 'quark-fn',
      subject: 'sub-legacy',
      label: 'Legacy',
      accessToken: 'acc-leg',
      refreshToken: 'ref-leg',
      expiresAt: baseUnix + 12 * 3600,
    );
    expect(legacy12h.isExpiringSoon(now: baseTime), isTrue);
    final legacy45m = legacy12h.copyWith(expiresAt: baseUnix + 45 * 60);
    expect(legacy45m.isExpiringSoon(now: baseTime), isFalse);
    final legacy8m = legacy12h.copyWith(expiresAt: baseUnix + 8 * 60);
    expect(legacy8m.isExpiringSoon(now: baseTime), isTrue);
  });

  test(
    'Aliyun grant with oplist tokenSource refreshes via renewapi without DSplay session and retries on 401',
    () async {
      final proxy = StreamProxy();
      addTearDown(proxy.stop);
      final rotated = <OAuthDriveGrant>[];
      var listCalls = 0;

      final client = MockClient((req) async {
        if (req.url.host == 'api.oplist.org' && req.url.path == '/alicloud/renewapi') {
          expect(req.url.queryParameters['refresh_ui'], 'ref-oplist-1');
          expect(req.url.queryParameters['server_use'], 'true');
          expect(req.url.queryParameters['driver_txt'], 'alicloud_go');
          return http.Response(
            jsonEncode({'access_token': 'acc-oplist-2', 'refresh_token': 'ref-oplist-2', 'expires_in': 7200}),
            200,
          );
        }
        if (req.url.host == 'openapi.alipan.com' && req.url.path == '/adrive/v1.0/openFile/list') {
          listCalls++;
          final auth = req.headers['Authorization'];
          if (auth == 'Bearer acc-oplist-1') {
            return http.Response(jsonEncode({'code': 'AccessTokenExpired'}), 401);
          }
          expect(auth, 'Bearer acc-oplist-2');
          final payload = jsonDecode(req.body) as Map<String, dynamic>;
          expect(payload['drive_id'], 'space-ali-1');
          return http.Response(
            jsonEncode({
              'items': [
                {'file_id': 'f-1', 'name': 'Movies', 'type': 'folder'},
              ],
            }),
            200,
          );
        }
        throw StateError('Unexpected request: ${req.method} ${req.url}');
      });

      final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      const grant = OAuthDriveGrant(
        provider: 'aliyun',
        subject: 'ali-sub-1',
        label: 'Aliyun User',
        accessToken: 'acc-oplist-1',
        refreshToken: 'ref-oplist-1',
        space: 'space-ali-1',
        tokenSource: OAuthDriveGrant.tokenSourceOplist,
        oplistDriver: 'alicloud_go',
        oplistOrigin: 'https://api.oplist.org',
      );
      final mount = StorageMount(
        id: 'drive_aliyun_ali-sub-1',
        kind: StorageKind.oauthDrive,
        displayName: '阿里云盘',
        config: const {
          MountKeys.driveProvider: 'aliyun',
          MountKeys.driveAccount: 'ali-sub-1',
          MountKeys.driveRoot: 'root',
        },
        secrets: {MountKeys.secretOAuthGrant: grant.copyWith(expiresAt: nowUnix).toJsonString()},
      );

      final driver = OAuthDriveDriver(
        mount,
        () => null,
        proxy,
        httpClient: client,
        onGrantRotated: (g) => rotated.add(g),
      );
      addTearDown(driver.close);

      final entries = await driver.list('/');
      expect(entries, hasLength(1));
      expect(entries.single.name, 'Movies');
      expect(listCalls, 2);
      expect(rotated, hasLength(1));
      expect(rotated.single.accessToken, 'acc-oplist-2');
      expect(rotated.single.refreshToken, 'ref-oplist-2');
      expect(rotated.single.space, 'space-ali-1');
      expect(rotated.single.tokenSource, OAuthDriveGrant.tokenSourceOplist);
      expect(rotated.single.oplistDriver, 'alicloud_go');
      expect(rotated.single.oplistOrigin, 'https://api.oplist.org');
    },
  );

  test('Aliyun probeAccount distinguishes non-VIP member, active VIP/SVIP, and expired VIP', () async {
    final now = DateTime.utc(2026, 12, 4, 18, 0, 0);
    final nowUnix = now.millisecondsSinceEpoch ~/ 1000;
    final futureUnix = nowUnix + 86400;
    final pastUnix = nowUnix - 86400;

    final cases = <({Map<String, dynamic> vipResponse, String? wantTier})>[
      (vipResponse: {'identity': 'member', 'expire': 0}, wantTier: 'NORMAL'),
      (vipResponse: {'identity': 'vip', 'expire': futureUnix}, wantTier: 'VIP'),
      (vipResponse: {'identity': 'svip', 'expire': futureUnix}, wantTier: 'SUPER_VIP'),
      (vipResponse: {'identity': 'vip', 'expire': pastUnix}, wantTier: 'NORMAL'),
      (
        vipResponse: {
          'identity': 'member',
          'personal_rights_info': {'spu_id': 'non-vip', 'name': '普通用户', 'is_expires': false},
        },
        wantTier: 'NORMAL',
      ),
    ];

    for (final tc in cases) {
      final proxy = StreamProxy();
      final client = MockClient((req) async {
        if (req.url.path == '/adrive/v1.0/user/getSpaceInfo') {
          return http.Response(
            jsonEncode({
              'personal_space_info': {'used_size': 100, 'total_size': 1000},
            }),
            200,
          );
        }
        if (req.url.path == '/business/v1.0/user/getVipInfo') {
          return http.Response(
            jsonEncode(tc.vipResponse),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        throw StateError('Unexpected request: ${req.url}');
      });
      final mount = StorageMount(
        id: 'm-ali-tier',
        kind: StorageKind.oauthDrive,
        displayName: '阿里云盘',
        config: const {MountKeys.driveProvider: 'aliyun', MountKeys.driveAccount: 'u1'},
        secrets: {
          MountKeys.secretOAuthGrant: OAuthDriveGrant(
            provider: 'aliyun',
            subject: 'u1',
            label: 'User',
            accessToken: 'acc',
            refreshToken: 'ref',
            issuedAt: nowUnix,
            expiresAt: futureUnix,
            space: 'drv',
          ).toJsonString(),
        },
      );

      final snapshot = await withClock(Clock(() => now), () async {
        final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client);
        try {
          return await driver.probeAccount();
        } finally {
          await driver.close();
        }
      });
      await proxy.stop();
      expect(snapshot.memberTier, tc.wantTier, reason: tc.vipResponse.toString());
    }
  });

  test(
    'oplist grants for 115, 123, OneDrive, and Baidu refresh via renewapi with session null and retry 401',
    () async {
      final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      final cases =
          <
            ({
              String provider,
              String driverTxt,
              String renewPath,
              String listHost,
              String listPath,
              Map<String, dynamic> listBody,
            })
          >[
            (
              provider: '115',
              driverTxt: '115cloud_go',
              renewPath: '/115cloud/renewapi',
              listHost: 'proapi.115.com',
              listPath: '/open/ufile/files',
              listBody: {
                'count': 1,
                'data': [
                  {'fid': '10', 'fn': 'Movies', 'fc': '0'},
                ],
              },
            ),
            (
              provider: '123',
              driverTxt: '123cloud_oa',
              renewPath: '/123cloud/renewapi',
              listHost: 'open-api.123pan.com',
              listPath: '/api/v2/file/list',
              listBody: {
                'code': 0,
                'data': {
                  'lastFileId': -1,
                  'fileList': [
                    {'fileId': 10, 'filename': 'Movies', 'type': 1},
                  ],
                },
              },
            ),
            (
              provider: 'onedrive-personal',
              driverTxt: 'onedrive_go',
              renewPath: '/onedrive/renewapi',
              listHost: 'graph.microsoft.com',
              listPath: '/v1.0/me/drive/root/children',
              listBody: {
                'value': [
                  {'id': '10', 'name': 'Movies', 'folder': {}},
                ],
              },
            ),
            (
              provider: 'baidu',
              driverTxt: 'baiduyun_go',
              renewPath: '/baiduyun/renewapi',
              listHost: 'pan.baidu.com',
              listPath: '/rest/2.0/xpan/file',
              listBody: {
                'list': [
                  {'fs_id': 10, 'path': '/Movies', 'server_filename': 'Movies', 'isdir': 1},
                ],
              },
            ),
          ];

      for (final tc in cases) {
        final proxy = StreamProxy();
        final rotated = <OAuthDriveGrant>[];
        var listCalls = 0;

        final client = MockClient((req) async {
          if (req.url.host == 'api.oplist.org' && req.url.path == tc.renewPath) {
            expect(req.url.queryParameters['refresh_ui'], 'ref-1');
            expect(req.url.queryParameters['driver_txt'], tc.driverTxt);
            return http.Response(jsonEncode({'access_token': 'acc-2', 'refresh_token': 'ref-2'}), 200);
          }
          if (req.url.host == tc.listHost && req.url.path == tc.listPath) {
            listCalls++;
            final token = tc.provider == 'baidu'
                ? req.url.queryParameters['access_token']
                : req.headers['Authorization']?.replaceFirst('Bearer ', '');
            if (token == 'acc-1') {
              return http.Response(jsonEncode({'error': 'invalid_token'}), 401);
            }
            expect(token, 'acc-2');
            return http.Response(jsonEncode(tc.listBody), 200);
          }
          throw StateError('Unexpected ${tc.provider} request: ${req.method} ${req.url}');
        });

        final mount = StorageMount(
          id: 'm-oplist-${tc.provider}',
          kind: StorageKind.oauthDrive,
          displayName: tc.provider,
          config: {MountKeys.driveProvider: tc.provider, MountKeys.driveAccount: 'sub-1', MountKeys.driveRoot: 'root'},
          secrets: {
            MountKeys.secretOAuthGrant: OAuthDriveGrant(
              provider: tc.provider,
              subject: 'sub-1',
              label: 'Tester',
              accessToken: 'acc-1',
              refreshToken: 'ref-1',
              expiresAt: nowUnix,
              tokenSource: OAuthDriveGrant.tokenSourceOplist,
              oplistDriver: tc.driverTxt,
              oplistOrigin: 'https://api.oplist.org',
            ).toJsonString(),
          },
        );

        final driver = OAuthDriveDriver(
          mount,
          () => null,
          proxy,
          httpClient: client,
          onGrantRotated: (g) => rotated.add(g),
        );
        final entries = await driver.list('/');
        await driver.close();
        await proxy.stop();

        expect(entries, hasLength(1), reason: tc.provider);
        expect(entries.single.name, 'Movies', reason: tc.provider);
        expect(listCalls, 2, reason: tc.provider);
        expect(rotated, hasLength(1), reason: tc.provider);
        expect(rotated.single.accessToken, 'acc-2', reason: tc.provider);
        expect(rotated.single.refreshToken, 'ref-2', reason: tc.provider);
        expect(rotated.single.tokenSource, OAuthDriveGrant.tokenSourceOplist, reason: tc.provider);
      }
    },
  );

  test('all 6 OAuth drive providers parse modifiedAt and createdAt timestamps', () async {
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final cases =
        <
          ({
            String provider,
            String space,
            String fnClientId,
            String fnSignKey,
            String listPath,
            Map<String, dynamic> listBody,
            int? expectedModifiedMs,
            int? expectedCreatedMs,
            int? secondModifiedMs,
            int? secondCreatedMs,
          })
        >[
          (
            provider: 'onedrive-personal',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/v1.0/me/drive/root/children',
            listBody: {
              'value': [
                {
                  'id': '1',
                  'name': 'alpha.mkv',
                  'size': 1024,
                  'lastModifiedDateTime': '2026-10-01T12:00:00Z',
                  'createdDateTime': '2026-09-20T08:30:00Z',
                },
                {'id': '2', 'name': 'empty.mkv', 'size': 512, 'lastModifiedDateTime': '', 'createdDateTime': null},
              ],
            },
            expectedModifiedMs: DateTime.utc(2026, 10, 1, 12, 0, 0).millisecondsSinceEpoch,
            expectedCreatedMs: DateTime.utc(2026, 9, 20, 8, 30, 0).millisecondsSinceEpoch,
            secondModifiedMs: null,
            secondCreatedMs: null,
          ),
          (
            provider: 'aliyun',
            space: 'space-1',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/adrive/v1.0/openFile/list',
            listBody: {
              'items': [
                {
                  'file_id': '1',
                  'name': 'alpha.mkv',
                  'type': 'file',
                  'size': 1024,
                  'updated_at': '2026-10-02T05:00:00.250Z',
                  'created_at': '2026-09-21T01:00:00Z',
                },
                {'file_id': '2', 'name': 'empty.mkv', 'type': 'file', 'size': 512},
              ],
            },
            expectedModifiedMs: DateTime.utc(2026, 10, 2, 5, 0, 0, 250).millisecondsSinceEpoch,
            expectedCreatedMs: DateTime.utc(2026, 9, 21, 1, 0, 0).millisecondsSinceEpoch,
            secondModifiedMs: null,
            secondCreatedMs: null,
          ),
          (
            provider: 'quark-fn',
            space: '',
            fnClientId: 'fn-client',
            fnSignKey: 'fn-secret',
            listPath: '/open/v1/file/list',
            listBody: {
              'data': {
                'file_list': [
                  {
                    'fid': '1',
                    'filename': 'alpha.mkv',
                    'file_type': '1',
                    'size': 1024,
                    'updated_at': 1760000000123,
                    'created_at': 1759000000456,
                  },
                  {
                    'fid': '2',
                    'filename': 'empty.mkv',
                    'file_type': '1',
                    'size': 512,
                    'updated_at': 0,
                    'created_at': 0,
                  },
                ],
                'last_page': true,
              },
            },
            expectedModifiedMs: 1760000000123,
            expectedCreatedMs: 1759000000456,
            secondModifiedMs: null,
            secondCreatedMs: null,
          ),
          (
            provider: 'baidu',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/rest/2.0/xpan/file',
            listBody: {
              'list': [
                {
                  'fs_id': 1,
                  'server_filename': 'alpha.mkv',
                  'isdir': 0,
                  'size': 1024,
                  'server_mtime': 1760000000,
                  'server_ctime': 1759000000,
                },
                {'fs_id': 2, 'server_filename': 'empty.mkv', 'isdir': 0, 'size': 512, 'server_mtime': 0},
              ],
            },
            expectedModifiedMs: 1760000000 * 1000,
            expectedCreatedMs: 1759000000 * 1000,
            secondModifiedMs: null,
            secondCreatedMs: null,
          ),
          (
            provider: '123',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/api/v2/file/list',
            listBody: {
              'code': 0,
              'data': {
                'lastFileId': -1,
                'fileList': [
                  {
                    'fileId': 1,
                    'filename': 'alpha.mkv',
                    'type': 0,
                    'size': 1024,
                    'updateAt': '2026-10-03 10:20:30',
                    'createAt': '2026-10-01 08:00:00',
                  },
                  {'fileId': 2, 'filename': 'empty.mkv', 'type': 0, 'size': 512},
                ],
              },
            },
            expectedModifiedMs: DateTime.parse('2026-10-03 10:20:30').millisecondsSinceEpoch,
            expectedCreatedMs: DateTime.parse('2026-10-01 08:00:00').millisecondsSinceEpoch,
            secondModifiedMs: null,
            secondCreatedMs: null,
          ),
          (
            provider: '115',
            space: '',
            fnClientId: '',
            fnSignKey: '',
            listPath: '/open/ufile/files',
            listBody: {
              'count': 2,
              'data': [
                {
                  'fid': '1',
                  'fn': 'alpha.mkv',
                  'fc': '1',
                  'pc': 'p1',
                  'fs': '1024',
                  'upt': '1760000005',
                  'uppt': '1759000005',
                },
                {'fid': '2', 'fn': 'empty.mkv', 'fc': '1', 'pc': 'p2', 'fs': '512', 'upt': '0', 'uppt': ''},
              ],
            },
            expectedModifiedMs: 1760000005 * 1000,
            expectedCreatedMs: 1759000005 * 1000,
            secondModifiedMs: null,
            secondCreatedMs: null,
          ),
        ];

    for (final tc in cases) {
      final proxy = StreamProxy();
      final client = MockClient((req) async {
        if (req.url.path == tc.listPath) {
          if (tc.provider == 'onedrive-personal') {
            final select = req.url.queryParameters[r'$select'] ?? '';
            expect(select, contains('lastModifiedDateTime'));
            expect(select, contains('createdDateTime'));
          }
          return http.Response(jsonEncode(tc.listBody), 200);
        }
        throw StateError('Unexpected ${tc.provider} request: ${req.method} ${req.url}');
      });

      final grant = OAuthDriveGrant(
        provider: tc.provider,
        subject: 'user-1',
        label: 'Test',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        expiresAt: nowUnix,
        space: tc.space,
        fnClientId: tc.fnClientId,
        fnSignKey: tc.fnSignKey,
      );
      final mount = StorageMount(
        id: 'm-ts-${tc.provider}',
        kind: StorageKind.oauthDrive,
        displayName: tc.provider,
        config: {MountKeys.driveProvider: tc.provider, MountKeys.driveAccount: 'user-1', MountKeys.driveRoot: 'root'},
        secrets: {MountKeys.secretOAuthGrant: grant.toJsonString()},
      );
      final driver = OAuthDriveDriver(mount, () => null, proxy, httpClient: client);
      final entries = await driver.list('/');
      await driver.close();
      await proxy.stop();

      expect(entries, hasLength(2), reason: tc.provider);
      expect(entries.first.modifiedAt?.millisecondsSinceEpoch, tc.expectedModifiedMs, reason: tc.provider);
      expect(entries.first.createdAt?.millisecondsSinceEpoch, tc.expectedCreatedMs, reason: tc.provider);
      expect(entries.last.modifiedAt?.millisecondsSinceEpoch, tc.secondModifiedMs, reason: tc.provider);
      expect(entries.last.createdAt?.millisecondsSinceEpoch, tc.secondCreatedMs, reason: tc.provider);
    }
  });
}
