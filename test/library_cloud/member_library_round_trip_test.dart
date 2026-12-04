import 'document_test_views.dart';
import 'package:ttplay/library/local_library_client.dart';
import 'package:ttplay/services/playback_initialization_types.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:ttplay/library/library_scanner.dart';
import 'package:ttplay/library/library_scraper.dart';
import 'package:ttplay/library/scrapers/scraped_metadata.dart';
import 'package:ttplay/storage/drivers/quark_storage_driver.dart';
import 'package:ttplay/storage/storage_driver.dart';
import 'package:ttplay/library/library_account_state.dart';
import 'package:ttplay/library/library_scan_service.dart';
import 'package:ttplay/library/deterministic_keys.dart';
import '../test_helpers/webdav_origin.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/session/account_qr_login.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/library_cloud/cloud_api_client.dart';
import 'package:ttplay/library_cloud/member_library_sync.dart';
import 'package:ttplay/library_cloud/member_sync_outbox.dart';
import 'package:ttplay/library_cloud/projection_sync.dart';
import 'package:ttplay/session/app_session_controller.dart';
import 'package:ttplay/storage/mount_manager.dart';
import 'package:ttplay/storage/mount_registry.dart';
import 'package:ttplay/storage/storage_mount.dart';
import 'package:ttplay/services/credential_vault.dart';
import '../test_helpers/prefs.dart';
import '../test_helpers/backend_client_fixtures.dart';
import 'package:ttplay/connection/connection_registry.dart';
import 'package:ttplay/library/member_source_store.dart';
import 'package:ttplay/iptv/iptv_models.dart';
import 'package:ttplay/iptv/iptv_provider.dart';

class _Traffic extends http.BaseClient {
  final inner = http.Client();
  final uploads = <Map<String, dynamic>>[];
  final pulls = <int>[];
  final postBytes = <int>[];
  final batches = <int>[];
  bool offline = false;
  Future<void> Function()? beforePost;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw const SocketException('test device offline');
    if (request.url.path == MemberLibrarySync.endpoint) {
      if (request is http.Request && request.method == 'POST') {
        final items = (jsonDecode(request.body)['items'] as List).cast<Map<String, dynamic>>();
        uploads.addAll(items);
        postBytes.add(request.bodyBytes.length);
        batches.add(items.length);
        await beforePost?.call();
      } else if (request.method == 'GET') {
        pulls.add(int.parse(request.url.queryParameters['after'] ?? '0'));
      }
    }
    return inner.send(request);
  }

  @override
  void close() => inner.close();
}

class _QuarkListing extends QuarkStorageDriver {
  _QuarkListing() : super(cookie: 'fixture', mode: QuarkMode.pc);
  final files = <StorageEntry>[];

  @override
  Future<List<StorageEntry>> list(String path, {StorageEntry? parent}) async => files;

  @override
  Future<List<({StorageEntry entry, String parentId, int updatedAt})>> searchUpdatedPage(
    int page, {
    int size = 100,
  }) async => [
    for (final f in files.take(size))
      (entry: f, parentId: rootFolderId, updatedAt: f.modifiedAt!.millisecondsSinceEpoch),
  ];
}

class _MovieMetadata extends Fake implements MetadataProvider {
  _MovieMetadata(this.autoId);
  final String autoId;
  @override
  String get source => 'tmdb';
  ScrapedCandidate candidate(String id) => ScrapedCandidate(source: source, id: id, title: 'Orbit', year: 2024);
  @override
  Future<List<ScrapedCandidate>> searchMovie(String title, {int? year}) async => [candidate(autoId)];
  @override
  Future<ScrapedTitle> movie(String id) async => ScrapedTitle(source: source, tmdbId: id, title: 'Orbit', year: 2024);
}

class _SeriesMetadata extends _MovieMetadata {
  _SeriesMetadata() : super('9876');
  @override
  Future<List<ScrapedCandidate>> searchShow(String title, {int? year}) async => [candidate(autoId)];
  @override
  Future<ScrapedTitle> show(String id) async =>
      ScrapedTitle(source: source, tmdbId: id, title: 'Orbit', year: 2024, category: LibraryTypes.anime);
  @override
  Future<ScrapedSeason?> season(String id, int number) async => ScrapedSeason(
    number: number,
    episodes: [
      for (final episode in [8, 9]) ScrapedEpisode(number: episode, title: 'Orbit $episode'),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = Platform.environment['TTPLAY_TEST_MEMBER_SERVER'];
  test('guest library survives register, second-device login, resume and logout against the Go API', () async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previous);
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final a = AppDatabase.forTesting(NativeDatabase.memory()), b = AppDatabase.forTesting(NativeDatabase.memory());
    final ma = MountManager(MountRegistry(a)), mb = MountManager(MountRegistry(b));
    final ca = AppSessionController(db: a, mountManager: ma), cb = AppSessionController(db: b, mountManager: mb);
    addTearDown(() async {
      ca.dispose();
      cb.dispose();
      await ma.dispose();
      await mb.dispose();
      await a.close();
      await b.close();
    });
    final guestSources = MemberSourceStore(a), peerSources = MemberSourceStore(b);
    final iptvA = IptvProvider(sourceStore: guestSources), iptvB = IptvProvider(sourceStore: peerSources);
    addTearDown(iptvA.dispose);
    addTearDown(iptvB.dispose);
    const playlist = 'https://tv.invalid/list.m3u?key=PrivateA';
    final subscription = IptvSource(id: MemberSourceStore.playlistId(playlist), name: 'Live', m3uUrl: playlist);
    await iptvA.addLocalSource(subscription);
    final emby = testEmbyConnection(
      accessToken: 'device-only-secret',
      baseUrl: 'https://emby.invalid/media?api_key=private-device-key',
    );
    await ConnectionRegistry(a).upsert(emby);
    final repo = LibraryRepository(a);
    await ma.registry.upsert(
      const StorageMount(
        id: 'nas',
        kind: StorageKind.webdav,
        displayName: 'NAS',
        config: {MountKeys.baseUrl: 'https://nas.invalid/dav'},
        secrets: {MountKeys.secretPassword: 'dav-private'},
      ),
    );
    final id = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: 'movie',
        libraryType: 'movie',
        workKey: const Value('tmdb:movie:42'),
        tmdbId: const Value('42'),
        scrapedAt: const Value(1),
        title: 'Movie',
        sortTitle: 'movie',
        addedAt: 1,
        updatedAt: 1,
      ),
    );
    final file = await repo.upsertFile(mountId: 'nas', path: '/Movie.mkv', role: 'video', scanId: 1);
    await repo.assignFile(file, id);
    await repo.setProgress(id, positionMs: 20000);
    final watchList = await repo.createList(kind: 'playlist', title: 'Watch later');
    await repo.addToList(watchList, id);
    final user = await ca.registerSelfHosted(serverUrl: url!, username: 'roundtrip', password: 'Test-Roundtrip-4321');
    final peer = await cb.loginSelfHosted(serverUrl: url, username: 'roundtrip', password: 'Test-Roundtrip-4321');
    expect(peer.scopeKey, user.scopeKey);
    expect(peer.masterKeyB64, user.masterKeyB64);
    final apiA = CloudApiClient(baseUrl: url, accessToken: user.accessToken),
        apiB = CloudApiClient(baseUrl: url, accessToken: peer.accessToken);
    addTearDown(apiA.close);
    addTearDown(apiB.close);
    final left = MemberLibrarySync(a, ma, apiA, user.scopeKey, 'device-a', base64Decode(user.masterKeyB64!)),
        right = MemberLibrarySync(b, mb, apiB, peer.scopeKey, 'device-b', base64Decode(peer.masterKeyB64!));
    await left.run();
    await right.run();
    expect((await mb.registry.list()).single.secret(MountKeys.secretPassword), 'dav-private');
    expect((await documentFiles(b)).single.path, '/Movie.mkv');
    await iptvA.setSessionScope(isSelfHosted: true, accountScopeKey: user.scopeKey);
    await iptvB.setSessionScope(isSelfHosted: true, accountScopeKey: peer.scopeKey);
    await iptvB.loadLocalSources();
    expect(iptvB.sources.single.m3uUrl, playlist);
    final bookmark = (await peerSources.list(peer.scopeKey, 'connection')).single;
    expect(bookmark['urls'], ['https://emby.invalid/media']);
    expect(jsonEncode(bookmark), isNot(contains('private-device-key')));
    expect(bookmark['user'], emby.userId);
    expect(jsonEncode(bookmark), isNot(contains(emby.accessToken)));
    expect(jsonEncode(bookmark), isNot(contains(emby.deviceId)));
    expect(await ConnectionRegistry(b).list(), isEmpty);
    final remoteRecords = (await apiB.getJson(MemberLibrarySync.endpoint))['items'] as List;
    expect(remoteRecords.where((e) => e['kind'] == 'connection'), hasLength(1));
    expect(remoteRecords.where((e) => e['kind'] == 'iptv'), hasLength(1));
    expect(jsonEncode(remoteRecords), isNot(contains(playlist)));
    await iptvB.updateLocalSource(subscription.copyWith(name: 'Edited on B'));
    await right.run();
    await left.run();
    expect((await guestSources.list(user.scopeKey, 'iptv')).single['name'], 'Edited on B');
    await iptvB.removeLocalSource(subscription.id);
    await right.run();
    await left.run();
    expect(await guestSources.list(user.scopeKey, 'iptv', includeDevice: true), isEmpty);
    final restoredNas = (await mb.registry.list()).single;
    await mb.save(restoredNas.copyWith(secrets: {MountKeys.secretPassword: 'rotated-on-second-device'}));
    await right.run();
    await left.run();
    expect((await ma.registry.get('nas'))!.secret(MountKeys.secretPassword), 'rotated-on-second-device');
    final writes = MemberSyncOutbox(a, apiA, user.scopeKey);
    await writes.drain();
    final downstream = CloudProjectionSyncClient(apiB);
    expect((await downstream.listAllProgress()).single['position_ms'], 20000);
    expect((await downstream.listLists(includeEntries: true)).single['entries'], hasLength(1));
    await repo.setProgress(id, positionMs: 35000);
    await writes.drain();
    expect((await downstream.listAllProgress()).single['position_ms'], 35000);
    final guestApi = CloudApiClient(baseUrl: url, accessToken: '');
    addTearDown(guestApi.close);
    final qr = await AccountQrLogin.start(guestApi, deviceName: 'Roundtrip TV', platform: 'android', deviceClass: 'tv');
    expect(qr.code, isNot(contains(qr.pollSecret)));
    expect(await qr.poll(), isNull);
    final target = await AccountQrLogin.inspect(apiA, qr.code);
    expect(target.deviceName, 'Roundtrip TV');
    await target.confirm(apiA, user);
    final tv = await qr.poll();
    expect(tv!.scopeKey, user.scopeKey);
    expect(tv.masterKeyB64, user.masterKeyB64);
    await expectLater(qr.poll(), throwsA(isA<CloudApiException>()));
    final separate = await cb.registerSelfHosted(
      serverUrl: url,
      username: 'second_account',
      password: 'Independent-4321',
    );
    expect(separate.masterKeyB64, isNot(user.masterKeyB64));
    expect(separate.scopeKey, isNot(user.scopeKey));
    final childApi = CloudApiClient(baseUrl: url, accessToken: separate.accessToken);
    addTearDown(childApi.close);
    expect((await childApi.getJson(MemberLibrarySync.endpoint))['items'], isEmpty);
    await ca.selectOfflineMode();
    expect((await repo.getItem(id))?.state?.positionMs, 35000);
    expect((await ma.registry.get('nas'))!.secret(MountKeys.secretPassword), 'rotated-on-second-device');
    await iptvA.setSessionScope(isSelfHosted: false, accountScopeKey: user.scopeKey);
    await iptvA.loadLocalSources();
    expect(iptvA.sources, isEmpty);
    await cb.selectOfflineMode();
    await iptvB.setSessionScope(isSelfHosted: false, accountScopeKey: separate.scopeKey);
    await iptvB.loadLocalSources();
    expect(iptvB.sources, isEmpty);
    expect(await mb.registry.list(), isEmpty);
    expect(await cb.completeQrLogin(tv, isCurrent: () => true), isTrue);
    final tvApi = CloudApiClient(baseUrl: url, accessToken: tv.accessToken);
    addTearDown(tvApi.close);
    final restored = MemberLibrarySync(b, mb, tvApi, tv.scopeKey, tv.deviceId!, base64Decode(tv.masterKeyB64!));
    await restored.run();
    expect((await mb.registry.list()).single.secret(MountKeys.secretPassword), 'rotated-on-second-device');
  }, skip: url == null ? 'Run Go TestFlutterMemberLibraryRoundTrip with TTPLAY_TEST_FLUTTER set' : false);
  test('WebDAV scans and directory deltas converge over the Go API', () async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dav = await WebDavOrigin.start();
    addTearDown(() => dav.server.close(force: true));
    dav.files['Movies/One.mkv'] = 120;
    final a = AppDatabase.forTesting(NativeDatabase.memory()), b = AppDatabase.forTesting(NativeDatabase.memory());
    final ma = MountManager(MountRegistry(a)), mb = MountManager(MountRegistry(b));
    final ca = AppSessionController(db: a, mountManager: ma), cb = AppSessionController(db: b, mountManager: mb);
    final repo = LibraryRepository(a), peer = LibraryRepository(b);
    final scanner = LibraryScanner(a, repo), peerScanner = LibraryScanner(b, peer);
    final scans = LibraryScanService(repository: repo, scanner: scanner, mounts: ma);
    final peerScans = LibraryScanService(repository: peer, scanner: peerScanner, mounts: mb);
    addTearDown(() async {
      scans.dispose();
      peerScans.dispose();
      ca.dispose();
      cb.dispose();
      await ma.dispose();
      await mb.dispose();
      await a.close();
      await b.close();
    });
    final mount = StorageMount(
      id: 'dav',
      kind: StorageKind.webdav,
      displayName: 'NAS',
      config: {
        MountKeys.baseUrl: dav.url('primary'),
        MountKeys.fallbackUrls: [dav.url('backup1'), dav.url('backup2')],
        MountKeys.username: 'Alice',
        MountKeys.includePaths: ['/Movies'],
      },
    );
    await ma.registry.upsert(mount);
    await ma.probeAll();
    expect(ma.statusOf(mount.id), MountOnlineStatus.onlineFallback);
    expect(dav.requests, ['primary/', 'backup1/', 'backup2/']);
    expect((await scans.scan(mount))!.videos, 1);
    expect(dav.requests.last, 'backup2/Movies');
    Future<void> match(LibraryRepository library, String path, String tmdb) async {
      final db = library.database;
      final f = await (db.select(db.libraryFiles)..where((t) => t.path.equals(path))).getSingle();
      final id = await library.insertItem(
        LibraryItemsCompanion.insert(
          kind: 'movie',
          libraryType: 'movie',
          workKey: Value('tmdb:movie:$tmdb'),
          tmdbId: Value(tmdb),
          title: tmdb,
          sortTitle: tmdb,
          addedAt: 1,
          updatedAt: 1,
        ),
      );
      await library.assignFile(f.id, id, locked: true);
    }

    await match(repo, '/Movies/One.mkv', '101');
    final user = await ca.registerSelfHosted(serverUrl: url!, username: 'webdav_scan', password: 'Local-Dav-Test-4321');
    final peerSession = await cb.loginSelfHosted(
      serverUrl: url,
      username: 'webdav_scan',
      password: 'Local-Dav-Test-4321',
    );
    final ta = _Traffic(), tb = _Traffic();
    final apiA = CloudApiClient(baseUrl: url, accessToken: user.accessToken, httpClient: ta);
    final apiB = CloudApiClient(baseUrl: url, accessToken: peerSession.accessToken, httpClient: tb);
    addTearDown(apiA.close);
    addTearDown(apiB.close);
    final key = base64Decode(user.masterKeyB64!);
    final left = MemberLibrarySync(a, ma, apiA, user.scopeKey, 'left', key);
    final right = MemberLibrarySync(b, mb, apiB, user.scopeKey, 'right', key);
    addTearDown(left.close);
    addTearDown(right.close);
    await left.run();
    await right.run();
    expect(ta.pulls.first, 0);
    expect(ta.uploads.map((r) => r['kind']), unorderedEquals(['mount', 'range', 'folder', 'credential', 'media']));
    expect(tb.uploads, isEmpty);
    final restored = (await mb.registry.list()).single;
    expect(restored.fallbackAddresses, mount.fallbackAddresses);
    expect(await b.select(b.libraryFiles).get(), isEmpty);
    expect((await documentFiles(b)).single.path, '/Movies/One.mkv');
    final restoredClient = LocalLibraryClient(repository: peer, mounts: mb);
    final docItem = (await peer.findByWorkKey('tmdb:movie:101'))!;
    final restoredDetail = (await restoredClient.fetchItem('${docItem.id}'))!;
    await mb.probeAll();
    final playback = await restoredClient.getPlaybackInitialization(
      PlaybackInitializationOptions(metadata: restoredDetail, selectedMediaIndex: 0),
    );
    final videoResponse = await http.get(Uri.parse(playback.videoUrl!));
    expect(videoResponse.statusCode, 200);
    expect(videoResponse.bodyBytes, hasLength(dav.files['Movies/One.mkv']!));
    expect(Uri.parse(playback.videoUrl!).path, endsWith('/One.mkv'));
    expect(await b.select(b.libraryFiles).get(), isEmpty);
    // A fresh scan on a healthy route with identical contents sends nothing.
    dav.routes.add('backup1');
    await ma.probeAll();
    final live = ma.driverFor(mount);
    await live.list('/');
    expect(dav.requests.last, 'backup1/');
    await ma.probeAll();
    expect(identical(live, ma.driverFor(mount)), isTrue);
    ta.uploads.clear();
    await scans.scan(mount);
    await left.run();
    expect(ta.uploads, isEmpty);
    dav.routes.add('primary');
    await ma.probeAll();
    expect(ma.statusOf('dav'), MountOnlineStatus.onlinePrimary);
    // Scanning a file already restored from the account reuses the row and sends no duplicate.
    await mb.probeAll();
    await peerScans.updateMounts([restored], LibraryUpdateMode.full);
    await right.run();
    expect(tb.uploads, isEmpty);
    expect(await b.select(b.libraryFiles).get(), hasLength(1));
    tb.uploads.clear();
    dav.files['Movies/Two.mkv'] = 200;
    expect(await peerScanner.refreshSingleDirectory(restored, mb.driverFor(restored), '/Movies'), isTrue);
    await match(peer, '/Movies/Two.mkv', '102');
    await right.run();
    await left.run();
    expect(tb.uploads.map((r) => r['kind']), unorderedEquals(['media']));
    expect((await documentFiles(a)).map((f) => f.path), unorderedEquals(['/Movies/One.mkv', '/Movies/Two.mkv']));
    tb.uploads.clear();
    expect(await peerScanner.refreshSingleDirectory(restored, mb.driverFor(restored), '/Movies'), isFalse);
    await right.run();
    expect(tb.uploads, isEmpty);
    dav.incomplete = true;
    expect(await peerScans.scan(restored), isNull);
    await right.run();
    expect(tb.uploads, isEmpty);
    expect(await b.select(b.libraryFiles).get(), hasLength(2));
    dav.incomplete = false;
    dav.routes.clear();
    await peerScans.rebuildAllMounts();
    await right.run();
    expect(tb.uploads, isEmpty);
    expect(await b.select(b.libraryFiles).get(), hasLength(2));
    dav.routes.add('primary');
    dav.files.remove('Movies/Two.mkv');
    final missing = await (b.select(b.libraryFiles)..where((f) => f.path.equals('/Movies/Two.mkv'))).getSingle();
    expect(await peerScanner.refreshSingleDirectory(restored, mb.driverFor(restored), '/Movies'), isFalse);
    await right.run();
    await left.run();
    expect(tb.uploads, isEmpty);
    expect((await documentFiles(a)).map((f) => f.path), unorderedEquals(['/Movies/One.mkv', '/Movies/Two.mkv']));
    dav.files['Movies/Two.mkv'] = 200;
    expect(await peerScanner.refreshSingleDirectory(restored, mb.driverFor(restored), '/Movies'), isFalse);
    final back = await (b.select(b.libraryFiles)..where((f) => f.path.equals('/Movies/Two.mkv'))).getSingle();
    expect((back.id, back.itemId, back.matchLocked), (missing.id, missing.itemId, true));
    dav.files.remove('Movies/Two.mkv');
    // Discard and restore the downloaded catalog just as an account switch does.
    dav.files['Movies/Three.mkv'] = 300;
    expect(await peerScanner.refreshSingleDirectory(restored, mb.driverFor(restored), '/Movies'), isTrue);
    await match(peer, '/Movies/Three.mkv', '103');
    await right.run();
    await left.run();
    await b.transaction(() => LibraryAccountState(b).removeCloudCatalog());
    await right.run();
    dav.files.remove('Movies/Three.mkv');
    final reprojected = (await mb.registry.list()).single;
    await peerScans.updateMounts([reprojected], LibraryUpdateMode.full);
    await right.run();
    await left.run();
    final allPaths = ['/Movies/One.mkv', '/Movies/Two.mkv', '/Movies/Three.mkv'];
    expect((await documentFiles(a)).map((f) => f.path), unorderedEquals(allPaths));
    expect((await documentFiles(b)).map((f) => f.path), unorderedEquals(allPaths));
    final afterScan = (await apiA.getJson(MemberLibrarySync.endpoint))['items'] as List;
    expect(afterScan.where((r) => r['kind'] == 'media' && r['deleted'] != true), hasLength(3));

    // Independently adding the same DAV config (different row ID) must coalesce.
    await mb.registry.upsert(
      StorageMount(
        id: 'manual-b',
        kind: restored.kind,
        displayName: 'NAS',
        config: {
          ...mount.config,
          MountKeys.includePaths: ['/Series'],
        },
      ),
    );
    await right.run();
    final entities = (await apiA.getJson(MemberLibrarySync.endpoint))['items'] as List;
    expect(entities.where((e) => e['kind'] == 'mount'), hasLength(1));
    expect(entities.where((e) => e['kind'] == 'folder'), hasLength(2));
    await left.run();
    expect((await ma.registry.get('dav'))!.configStringList(MountKeys.includePaths), ['/Movies', '/Series']);
    expect((await mb.registry.get('manual-b'))!.configStringList(MountKeys.includePaths), ['/Movies', '/Series']);
    for (final variant in [
      mount.copyWith(config: {...mount.config, MountKeys.baseUrl: dav.url('backup1')}),
      mount.copyWith(config: {...mount.config, MountKeys.username: 'Bob'}),
    ]) {
      await mb.registry.upsert(
        StorageMount(
          id: DeterministicKeys.deterministicSourceId(variant),
          kind: variant.kind,
          displayName: 'other',
          config: variant.config,
        ),
      );
    }
    await right.run();
    expect(
      ((await apiA.getJson(MemberLibrarySync.endpoint))['items'] as List).where((r) => r['kind'] == 'mount'),
      hasLength(3),
    );
    final rowsBeforeLogout = {for (final f in await documentFiles(b)) f.path: f.id};
    await cb.selectOfflineMode();
    expect(cb.isOffline, isTrue);
    expect({for (final f in await documentFiles(b)) f.path: f.id}, rowsBeforeLogout);
    final before = (await b.customSelect('SELECT rev FROM member_sync_cursor').getSingle()).read<int>('rev');
    final cold = AppSessionController(db: b, mountManager: mb);
    addTearDown(cold.dispose);
    await cold.initialize();
    expect(cold.isOffline, isTrue);
    expect(cold.selfHostedSession, isNull);
    final offlineMovie = (await peer.findByWorkKey('tmdb:movie:101'))!;
    await peer.setProgress(offlineMovie.id, positionMs: 48000);
    final movie = (await repo.findByWorkKey('tmdb:movie:101'))!;
    final offlineDelta = await repo.upsertFile(
      mountId: 'dav',
      path: '/Movies/new-while-away.mkv',
      role: 'video',
      scanId: 3,
    );
    await repo.assignFile(offlineDelta, movie.id);
    await left.run();
    final again = await cold.loginSelfHosted(serverUrl: url, username: 'webdav_scan', password: 'Local-Dav-Test-4321');
    final traffic = _Traffic(), api = CloudApiClient(baseUrl: url, accessToken: again.accessToken, httpClient: traffic);
    final resumed = MemberLibrarySync(b, mb, api, again.scopeKey, 'right', key);
    addTearDown(api.close);
    addTearDown(resumed.close);
    await resumed.run();
    expect(traffic.pulls.first, before);
    final afterLogin = await documentFiles(b);
    expect(afterLogin.map((f) => f.path), unorderedEquals([...rowsBeforeLogout.keys, '/Movies/new-while-away.mkv']));
    expect({
      for (final f in afterLogin.where((f) => rowsBeforeLogout.containsKey(f.path))) f.path: f.id,
    }, rowsBeforeLogout);
    expect(traffic.uploads, isEmpty);
    await MemberSyncOutbox(b, api, again.scopeKey).drain();
    expect((await CloudProjectionSyncClient(apiA).listAllProgress()).single['position_ms'], 48000);

    // More changes than fit in a server page. All files are versions of one work.
    await a.transaction(() async {
      for (var i = 0; i < 105; i++) {
        final id = await repo.upsertFile(
          mountId: 'dav',
          path: '/Movies/version-$i.mkv',
          role: 'video',
          size: 1,
          scanId: 3,
        );
        await repo.assignFile(id, movie.id);
      }
    });
    ta.uploads.clear();
    ta.batches.clear();
    ta.postBytes.clear();
    await left.run();
    expect(ta.batches, [1]);
    expect(ta.uploads.every((r) => r['kind'] == 'media'), isTrue);
    final bulkBytes = ta.postBytes.reduce((a, b) => a + b);
    traffic.pulls.clear();
    await resumed.run();
    expect(traffic.pulls, hasLength(1));
    expect((await documentFiles(b)).where((f) => f.path.startsWith('/Movies/version-')), hasLength(105));
    ta.uploads.clear();
    ta.postBytes.clear();
    final modified = await (a.select(a.libraryFiles)..where((f) => f.path.equals('/Movies/version-0.mkv'))).getSingle();
    await repo.updateFile(modified.id, const LibraryFilesCompanion(size: Value(2)));
    await left.run();
    await resumed.run();
    expect(ta.uploads.single['kind'], 'media');
    final copy = (await documentFiles(b)).singleWhere((f) => f.path == '/Movies/version-0.mkv');
    expect(copy.size, 2);
    stdout.writeln(
      'WebDAV account index HTTP POST bodies: one media document with 105 added versions = $bulkBytes bytes, single file change = ${ta.postBytes.single} bytes',
    );
  }, skip: url == null ? 'Run through TestFlutterAccountLibraryRoundTrip' : false);
  test('Quark incremental scrapes, offline manual edits and concurrent manual matches converge', () async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    Future<
      ({
        AppDatabase db,
        LibraryScanner scan,
        LibraryScraper scrape,
        StorageMount mount,
        MemberLibrarySync sync,
        _Traffic traffic,
      })
    >
    device(String name, String autoId, {File? restoredMain}) async {
      final db = AppDatabase.forTesting(restoredMain == null ? NativeDatabase.memory() : NativeDatabase(restoredMain));
      final mounts = MountManager(MountRegistry(db));
      final repo = LibraryRepository(db);
      final controller = AppSessionController(db: db, mountManager: mounts);
      final session = name == 'A'
          ? await controller.registerSelfHosted(
              serverUrl: url!,
              username: 'quark_match',
              password: 'Fixture-Quark-4321',
            )
          : await controller.loginSelfHosted(serverUrl: url!, username: 'quark_match', password: 'Fixture-Quark-4321');
      final traffic = _Traffic();
      final api = CloudApiClient(baseUrl: url, accessToken: session.accessToken, httpClient: traffic);
      final sync = MemberLibrarySync(db, mounts, api, session.scopeKey, name, base64Decode(session.masterKeyB64!));
      final mount = StorageMount(
        id: name,
        kind: StorageKind.quark,
        displayName: 'Quark',
        secrets: {'verifiedAccountUid': 'fixture-uid'},
      );
      if (name != 'C') await mounts.registry.upsert(mount);
      addTearDown(() async {
        await sync.close();
        api.close();
        controller.dispose();
        await mounts.dispose();
        await db.close();
      });
      return (
        db: db,
        scan: LibraryScanner(db, repo),
        scrape: LibraryScraper(db, repo, providers: [_MovieMetadata(autoId)]),
        mount: mount,
        sync: sync,
        traffic: traffic,
      );
    }

    Future<LibraryFileRow> file(AppDatabase db) async {
      final physical = await (db.select(
        db.libraryFiles,
      )..where((f) => f.remoteId.equals('fixture-fid'))).getSingleOrNull();
      if (physical != null) return physical;
      final files = await documentFiles(db);
      expect(
        files.where((f) => f.remoteId == 'fixture-fid'),
        hasLength(1),
        reason:
            'Documents: ${(await db.customSelect("SELECT media_id,document FROM library_items").get()).map((r) => r.data)}; versions: ${files.map((f) => (f.workKey, f.remoteId))}',
      );
      return files.singleWhere((f) => f.remoteId == 'fixture-fid');
    }

    Future<(String?, bool)> match(AppDatabase db) async {
      final f = await file(db);
      final item = (await LibraryRepository(db).getItem(f.itemId!))!.item;
      return (item.tmdbId, f.matchLocked);
    }

    Future<void> manual(AppDatabase db, LibraryScraper scraper, String id) async {
      await scraper.applyManualMatch((await file(db)).itemId!, _MovieMetadata(id).candidate(id), asShow: false);
    }

    // Both requests have read the same server version before the first write commits.
    Future<void> collide(MemberLibrarySync first, MemberLibrarySync second, _Traffic secondTraffic) async {
      final ready = Completer<void>(), release = Completer<void>();
      secondTraffic.beforePost = () async {
        if (!ready.isCompleted) ready.complete();
        await release.future;
      };
      final later = second.run();
      try {
        await ready.future.timeout(const Duration(seconds: 8));
        await first.run();
      } finally {
        release.complete();
        secondTraffic.beforePost = null;
        await later;
      }
    }

    final a = await device('A', '101');
    var b = await device('B', '102');
    final origin = _QuarkListing();
    addTearDown(origin.close);
    await Future.wait([
      for (final d in [a, b]) d.scan.scan(d.mount, origin),
    ]);
    StorageEntry entry(int size) => StorageEntry(
      path: '/Orbit (2024).mkv',
      name: 'Orbit (2024).mkv',
      isDirectory: false,
      id: 'fixture-fid',
      size: size,
      modifiedAt: DateTime.fromMillisecondsSinceEpoch(100000 + size),
    );
    origin.files.add(entry(10));
    await Future.wait([
      for (final d in [a, b])
        () async {
          await d.scan.scanQuarkIncremental(d.mount, origin, cancel: ScanCancelToken());
          await d.scrape.scrapePending();
        }(),
    ]);
    expect(await match(a.db), ('101', false));
    expect(await match(b.db), ('102', false));
    final originalFileIds = ((await file(a.db)).id, (await file(b.db)).id);
    await collide(a.sync, b.sync, b.traffic);
    expect(await match(a.db), ('101', false));
    expect(await match(b.db), ('101', false));

    b.traffic.offline = true;
    await manual(b.db, b.scrape, '103');
    await expectLater(b.sync.run(), throwsA(isA<SocketException>()));
    final backup = await Directory.systemTemp.createTemp('ttplay-main-only-');
    addTearDown(() => backup.delete(recursive: true));
    final mainFile = File('${backup.path}/ttplay_library.db');
    await b.db.customStatement('VACUUM main INTO ?', [mainFile.path]);
    b = await device('B', '102', restoredMain: mainFile);
    expect(await b.db.select(b.db.libraryFiles).get(), isEmpty);
    await b.scan.scan(b.mount, origin);
    expect(await match(b.db), ('103', true));
    expect((await file(b.db)).id, originalFileIds.$2);
    origin.files[0] = entry(20);
    await a.scan.scanQuarkIncremental(a.mount, origin, cancel: ScanCancelToken());
    await a.sync.run();
    b.traffic.offline = false;
    await b.sync.run();
    await a.sync.run();
    final c = await device('C', '');
    await c.sync.run();
    Future<void> verifyAll(String id) async {
      for (final d in [a, b, c]) {
        expect(await match(d.db), (id, true));
        expect((await file(d.db)).workKey, 'tmdb:movie:$id');
      }
      for (final d in [a, b, c]) {
        d.traffic.uploads.clear();
        d.traffic.batches.clear();
      }
      for (var n = 0; n < 2; n++) {
        await Future.wait([
          for (final d in [a, b, c]) d.sync.run(),
        ]);
      }
      for (final d in [a, b, c]) {
        expect(d.traffic.uploads, isEmpty);
        expect(d.traffic.batches, isEmpty);
      }
    }

    await verifyAll('103');
    expect((await file(c.db)).size, 20);
    expect((await file(b.db)).size, 10);
    await Future.wait([manual(a.db, a.scrape, '104'), manual(b.db, b.scrape, '105')]);
    await collide(a.sync, b.sync, b.traffic);
    await c.sync.run();
    expect(b.sync.lastMatchConflict, contains('Orbit'));
    await verifyAll('104');
    // The third device can correct a downloaded match without its own scan.
    await manual(c.db, c.scrape, '106');
    await c.sync.run();
    await Future.wait([a.sync.run(), b.sync.run()]);
    await verifyAll('106');
    // A manual edit made after the request was built must survive its own upload ACK.
    origin.files[0] = entry(30);
    await a.scan.scanQuarkIncremental(a.mount, origin, cancel: ScanCancelToken());
    a.traffic.beforePost = () async {
      a.traffic.beforePost = null;
      await manual(a.db, a.scrape, '107');
    };
    await a.sync.run();
    expect(await match(a.db), ('107', true));
    await a.sync.run();
    await Future.wait([b.sync.run(), c.sync.run()]);
    await verifyAll('107');
    // B edits only the match while its locally observed size is still 10.
    await manual(b.db, b.scrape, '108');
    await b.sync.run();
    await Future.wait([a.sync.run(), c.sync.run()]);
    await verifyAll('108');
    expect((await file(c.db)).size, 30);
    expect(((await file(a.db)).id, (await file(b.db)).id), originalFileIds);
  }, skip: url == null ? 'Run through TestFlutterAccountLibraryRoundTrip' : false);
  test('offline Quark episodes merge into one show document, including a stale concurrent POST', () async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    Future<({AppDatabase db, MemberLibrarySync sync, _Traffic traffic, StorageMount mount, CloudApiClient api})> device(
      String name,
    ) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final mounts = MountManager(MountRegistry(db));
      final session = AppSessionController(db: db, mountManager: mounts);
      const user = 'quark_episode_merge', pass = 'Fixture-Series-4321';
      final auth = name == 'A'
          ? await session.registerSelfHosted(serverUrl: url!, username: user, password: pass)
          : await session.loginSelfHosted(serverUrl: url!, username: user, password: pass);
      final traffic = _Traffic(),
          api = CloudApiClient(baseUrl: url, accessToken: auth.accessToken, httpClient: traffic);
      final sync = MemberLibrarySync(db, mounts, api, auth.scopeKey, name, base64Decode(auth.masterKeyB64!));
      final mount = StorageMount(
        id: name,
        kind: StorageKind.quark,
        displayName: 'Quark',
        secrets: {'verifiedAccountUid': 'fixture-series'},
      );
      if (name != 'C') await mounts.registry.upsert(mount);
      addTearDown(() async {
        await sync.close();
        api.close();
        traffic.close();
        session.dispose();
        await mounts.dispose();
        await db.close();
      });
      return (db: db, sync: sync, traffic: traffic, mount: mount, api: api);
    }

    final a = await device('A'), b = await device('B');
    await a.sync.run();
    await b.sync.run();
    await a.sync.run();
    Future<void> offlineScan(AppDatabase db, StorageMount mount, int episode) async {
      final origin = _QuarkListing();
      addTearDown(origin.close);
      final repo = LibraryRepository(db), scan = LibraryScanner(db, repo);
      await scan.scan(mount, origin);
      final file = 'Orbit.S01E${episode.toString().padLeft(2, '0')}.1080p.mkv';
      origin.files.add(
        StorageEntry(
          path: '/$file',
          name: file,
          id: 'quark-fid-$episode',
          isDirectory: false,
          size: episode * 1000,
          modifiedAt: DateTime.now(),
        ),
      );
      await scan.scanQuarkIncremental(mount, origin, cancel: ScanCancelToken());
      await LibraryScraper(db, repo, providers: [_SeriesMetadata()]).scrapePending();
      final work = (await LibraryRepository(db).documents.byKey('tmdb:show:9876:s1:e$episode'))!;
      final localSources = await LibraryRepository(db).versionsOf(work.item.id);
      expect(localSources.single.remoteId, 'quark-fid-$episode');
      final row = (await db.select(db.libraryFiles).get()).single;
      expect((row.matchState, row.workKey, row.syncEpisodeNumber), ('matched', 'tmdb:show:9876', episode));
    }

    a.traffic.offline = b.traffic.offline = true;
    await Future.wait([offlineScan(a.db, a.mount, 8), offlineScan(b.db, b.mount, 9)]);
    for (final d in [a, b]) {
      await expectLater(d.sync.run(), throwsA(isA<SocketException>()));
      d.traffic.offline = false;
    }
    // Hold B's already-built upload until A has committed against the common baseline.
    final ready = Completer<void>(), release = Completer<void>();
    b.traffic.beforePost = () async {
      if (!ready.isCompleted) ready.complete();
      await release.future;
    };
    final pending = b.sync.run();
    try {
      await ready.future.timeout(const Duration(seconds: 10));
      await a.sync.run();
    } finally {
      release.complete();
      await pending;
    }
    await a.sync.run();
    final c = await device('C');
    await c.sync.run();
    final records = (await c.api.getJson(MemberLibrarySync.endpoint))['items'] as List;
    expect(records.where((r) => r['kind'] == 'media'), hasLength(1));
    expect(records.where((r) => r['kind'] == 'work' || r['kind'] == 'file'), isEmpty);
    final changeTimes = <int>{};
    for (final d in [a, b, c]) {
      final row = await d.db
          .customSelect("SELECT document,sync_mark,changed_at FROM library_items WHERE media_id='tmdb:show:9876'")
          .getSingle();
      final doc = jsonDecode(row.read<String>('document')) as Map;
      expect(doc.keys, unorderedEquals(['media_id', 'library_type', 'seasons', 'changed_at', 'source_added_at']));
      expect(doc['source_added_at'], greaterThan(0));
      final changedAt = row.read<int>('changed_at');
      expect(changedAt, greaterThan(0));
      expect(doc['changed_at'], changedAt);
      changeTimes.add(changedAt);
      expect(doc['library_type'], 'anime');
      final anime = await LibraryRepository(d.db).queryTitles(const LibraryQuery(libraryType: LibraryTypes.anime));
      expect(anime.items.single.item.libraryType, LibraryTypes.anime);
      expect(anime.items.single.item.kind, LibraryKinds.show);
      final episodes = doc['seasons']['1'] as Map;
      expect(episodes.keys, unorderedEquals(['8', '9']));
      for (final e in [8, 9]) {
        expect((episodes['$e'] as Map).values.single['remote'], 'quark-fid-$e');
      }
      expect(row.data['sync_mark'], isNull);
      final files = await documentFiles(d.db);
      if (identical(d.db, c.db)) expect(await d.db.select(d.db.libraryFiles).get(), isEmpty);
      expect(
        files.map((f) => (f.remoteId, f.syncEpisodeNumber)),
        unorderedEquals([('quark-fid-8', 8), ('quark-fid-9', 9)]),
      );
      d.traffic.uploads.clear();
    }
    expect(changeTimes, hasLength(1));
    for (var i = 0; i < 2; i++) {
      await Future.wait([
        for (final d in [a, b, c]) d.sync.run(),
      ]);
    }
    for (final d in [a, b, c]) {
      expect(d.traffic.uploads, isEmpty);
    }
    stdout.writeln(
      'QUARK A/B offline, C fresh: one show; S01E08 + S01E09 on all devices; two repeat rounds: zero uploads',
    );
  }, skip: url == null ? 'Run through TestFlutterAccountLibraryRoundTrip' : false);
}
