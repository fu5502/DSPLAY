import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/connection/connection.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/iptv/iptv_channel_cache.dart';
import 'package:dsplay/iptv/iptv_models.dart';
import 'package:dsplay/iptv/iptv_provider.dart';
import 'package:dsplay/library/member_source_store.dart';
import 'package:dsplay/library_cloud/cloud_external_mirror_store.dart';
import 'package:dsplay/media/media_browser_dialect.dart';
import 'package:dsplay/services/credential_vault.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const sampleM3u = '''
#EXTM3U
#EXTINF:-1 group-title="央视",CCTV1综合
https://live.example.com/cctv1.m3u8
''';

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
  });

  test('CloudExternalMirrorStore encrypts credentials at rest and isolates accounts', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final store = CloudExternalMirrorStore(db);

    final snapshotA = CloudExternalMirrorSnapshot(
      iptvSources: const [
        IptvSource(
          id: 'cloud:tv_a',
          name: 'TV',
          m3uUrl: 'http://10.0.10.48:1905/interface.m3u',
          epgUrl: 'http://10.0.10.48:1905/playback.xml',
          userAgent: 'SecretUA',
          isCloud: true,
          cloudSourceId: 'tv_a',
        ),
      ],
      externalConnections: [
        JellyfinConnection(
          id: 'cloud-emby_a',
          baseUrl: 'http://10.0.10.20:8096',
          serverName: 'Home Emby',
          serverMachineId: 'emby-machine-a',
          userId: 'user-a',
          userName: 'alice',
          accessToken: 'super-secret-emby-token-xyz',
          deviceId: 'dev-a',
          dialect: MediaBrowserDialect.emby,
          createdAt: DateTime(2026, 11, 24),
        ),
      ],
    );
    const snapshotB = CloudExternalMirrorSnapshot(
      iptvSources: [
        IptvSource(
          id: 'cloud:tv_b',
          name: 'TV B',
          m3uUrl: 'http://10.0.20.48:1905/b.m3u',
          isCloud: true,
          cloudSourceId: 'tv_b',
        ),
      ],
      externalConnections: [],
    );

    await store.save('scope_a', snapshotA);
    await store.save('scope_b', snapshotB);

    // Raw DB value must be encrypted via CredentialVault without plaintext tokens or URLs.
    final rawRowA = await (db.select(
      db.syncMetadata,
    )..where((t) => t.key.equals(CloudExternalMirrorStore.keyForScope('scope_a')))).getSingleOrNull();
    expect(rawRowA, isNotNull);
    expect(CredentialVault.isProtected(rawRowA!.value), isTrue);
    expect(rawRowA.value, isNot(contains('super-secret-emby-token-xyz')));
    expect(rawRowA.value, isNot(contains('10.0.10.48')));

    final loadedA = await store.load('scope_a');
    final loadedB = await store.load('scope_b');
    expect(loadedA, isNotNull);
    expect(loadedA!.iptvSources, hasLength(1));
    expect(loadedA.iptvSources.single.name, 'TV');
    expect(loadedA.iptvSources.single.m3uUrl, 'http://10.0.10.48:1905/interface.m3u');
    expect(loadedA.iptvSources.single.epgUrl, 'http://10.0.10.48:1905/playback.xml');
    expect(loadedA.iptvSources.single.userAgent, 'SecretUA');
    expect(loadedA.externalConnections, hasLength(1));
    expect(loadedA.externalConnections.single.dialect, MediaBrowserDialect.emby);
    expect(loadedA.externalConnections.single.accessToken, 'super-secret-emby-token-xyz');
    expect(loadedA.externalConnections.single.serverMachineId, 'emby-machine-a');

    expect(loadedB, isNotNull);
    expect(loadedB!.iptvSources.single.name, 'TV B');
    expect(loadedB.externalConnections, isEmpty);
  });

  test('a restored personal playlist and its cached channels reopen offline', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final store = MemberSourceStore(db);
    final cacheDir = await Directory.systemTemp.createTemp('member_iptv_cache_');
    addTearDown(() async {
      // Playlist removal can still be closing its cache file on Windows.
      for (var attempt = 0; ; attempt++) {
        try {
          await cacheDir.delete(recursive: true);
          return;
        } on PathAccessException {
          if (attempt >= 10) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
    });
    final cache = IptvChannelCache(directoryProvider: () async => cacheDir);
    const source = IptvSource(id: 'restored', name: 'TV', m3uUrl: 'https://tv.invalid/list.m3u');
    await db.customStatement("INSERT INTO member_sync_active VALUES(1,'alice')");
    await store.put('iptv', source.id, source.toJson(), expectedScope: 'alice');
    final warm = IptvProvider(
      sourceStore: store,
      channelCache: cache,
      httpClientFactory: () => MockClient((_) async => http.Response.bytes(utf8.encode(sampleM3u), 200)),
    );
    await warm.setSessionScope(isSelfHosted: true, accountScopeKey: 'alice');
    await warm.ensureLoaded(warm.sources.single);
    expect(warm.channelsFor(source.id).single.name, 'CCTV1综合');
    warm.dispose();
    final restored = IptvProvider(
      sourceStore: store,
      channelCache: cache,
      httpClientFactory: () => MockClient((_) async => throw const SocketException('offline')),
    );
    addTearDown(restored.dispose);
    await restored.setSessionScope(isSelfHosted: true, accountScopeKey: 'alice');
    await restored.ensureLoaded(restored.sources.single);
    expect(restored.channelsFor(source.id).single.name, 'CCTV1综合');
    await restored.setSessionScope(isSelfHosted: false);
    expect(restored.sources, isEmpty);
    await restored.setSessionScope(isSelfHosted: true, accountScopeKey: 'alice');
    expect(restored.sources.single.name, 'TV');
    await store.put('iptv', source.id, null, expectedScope: 'alice');
    await restored.loadLocalSources();
    expect(restored.sources, isEmpty);
  });
}
