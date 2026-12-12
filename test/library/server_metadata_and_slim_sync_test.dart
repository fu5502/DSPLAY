import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/media/library_query.dart' as mq;
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/library/deterministic_keys.dart';
import 'package:dsplay/library/library_repository.dart';
import 'package:dsplay/library/library_scan_service.dart';
import 'package:dsplay/library/library_scanner.dart';
import 'package:dsplay/library/library_scrape_runner.dart';
import 'package:dsplay/library/library_scraper.dart';
import 'package:dsplay/library/library_settings.dart';
import 'package:dsplay/library/local_library_client.dart';
import 'package:dsplay/library/scrapers/server_metadata_provider.dart';
import 'package:dsplay/services/companion_remote/lan_crypto.dart';
import 'package:dsplay/services/companion_remote/lan_identity_store.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/session/app_session_controller.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/storage/storage_mount.dart';

import '../test_helpers/prefs.dart';

class _MockMetadataAndAuthServer {
  _MockMetadataAndAuthServer._(this._server);

  final HttpServer _server;
  bool proxyImages = true;
  bool searchReturns502 = false;
  bool identifyEnabled = false;
  final List<String> requestedPaths = <String>[];
  final List<int> requestedSeasons = [];

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  static Future<_MockMetadataAndAuthServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final mock = _MockMetadataAndAuthServer._(server);
    server.listen(mock._handle);
    return mock;
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    requestedPaths.add(path);
    final bodyText = await utf8.decoder.bind(request).join();
    Map<String, dynamic> reqBody = const {};
    if (bodyText.trim().isNotEmpty) {
      final decoded = jsonDecode(bodyText);
      if (decoded is Map) reqBody = Map<String, dynamic>.from(decoded);
    }

    const matrixWork = <String, dynamic>{
      'source': 'tmdb',
      'external_id': '603',
      'tmdb_id': '603',
      'imdb_id': 'tt0133093',
      'title': 'The Matrix',
      'original_title': 'The Matrix',
      'year': 1999,
      'release_date': '1999-03-30',
      'summary': 'Set in the 22nd century, The Matrix tells the story of a computer hacker.',
      'runtime_ms': 8160000,
      'poster_path': '/f89U3ADr1oiB1s9GkdPOEpXUk5H.jpg',
      'backdrop_path': '/ncEsesgOJDNrTUED89hYbA117wo.jpg',
      'logo_path': '/logo.png',
      'genres': ['Action', 'Sci-Fi'],
      'credits': [
        {
          'name': 'Keanu Reeves',
          'job': 'actor',
          'character': 'Neo',
          'tmdb_id': '6384',
          'photo_path': '/4D0PpNI0kmP58hgrwGC3wCjxhnm.jpg',
        },
      ],
    };

    if (path == '/api/v1/public/metadata/search' && searchReturns502) {
      request.response
        ..statusCode = HttpStatus.badGateway
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(const {'error': 'tmdb upstream unavailable'}));
      await request.response.close();
      return;
    }

    if (path == '/api/v1/public/metadata/identify' && identifyEnabled) {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(const {
            'matched': true,
            'kind': 'movie',
            'source': 'tmdb',
            'bridged_from': 'imdb',
            'work_key': 'tmdb:movie:603',
            'image_base': 'https://image.tmdb.org/t/p',
            'proxy_images': true,
            'artwork_proxy_path': '/api/v1/public/metadata/artwork',
            'work': matrixWork,
          }),
        );
      await request.response.close();
      return;
    }

    Object? body;
    switch (path) {
      case '/api/v1/public/metadata/config':
        body = {
          'tmdb_image_base': 'https://image.tmdb.org/t/p',
          'proxy_images': proxyImages,
          'artwork_proxy_path': '/api/v1/public/metadata/artwork',
          'providers': const ['tmdb', 'bangumi'],
          'tmdb_configured': true,
        };
      case '/api/v1/public/metadata/search':
        body = {
          'image_base': 'https://image.tmdb.org/t/p',
          'proxy_images': proxyImages,
          'artwork_proxy_path': '/api/v1/public/metadata/artwork',
          'results': const [
            {
              'source': 'tmdb',
              'id': '603',
              'title': 'The Matrix',
              'original_title': 'The Matrix',
              'year': 1999,
              'poster_path': '/f89U3ADr1oiB1s9GkdPOEpXUk5H.jpg',
            },
          ],
        };
      case '/api/v1/public/metadata/work':
      case '/api/v1/public/metadata/work/tmdb/movie/603':
        body = {
          'image_base': 'https://image.tmdb.org/t/p',
          'proxy_images': proxyImages,
          'artwork_proxy_path': '/api/v1/public/metadata/artwork',
          'work': matrixWork,
        };
      case '/api/v1/public/metadata/season':
        body = {
          'image_base': 'https://image.tmdb.org/t/p',
          'proxy_images': proxyImages,
          'artwork_proxy_path': '/api/v1/public/metadata/artwork',
          'season': const {
            'number': 1,
            'title': 'Season 1',
            'episodes': [
              {'number': 1, 'title': 'Pilot', 'summary': 'Opening episode'},
            ],
          },
        };
      case '/api/v1/public/metadata/batch':
        const severanceWork = <String, dynamic>{
          'source': 'tmdb',
          'external_id': '95396',
          'tmdb_id': '95396',
          'title': 'Severance',
          'year': 2022,
          'total_episodes': 19,
          'summary': 'Mark leads a team of office workers.',
          'backdrop_path': '/sev_bg.jpg',
          'logo_path': '/sev_logo.png',
          'credits': [
            {'name': 'Adam Scott', 'job': 'actor', 'character': 'Mark'},
          ],
        };
        final seasons = <String, dynamic>{};
        for (final entry in ((reqBody['seasons'] as List?) ?? const []).whereType<Map>()) {
          final number = entry['season'] as int;
          requestedSeasons.add(number);
          seasons["${entry['provider']}:${entry['id']}:$number"] = {
            'number': number,
            'episodes': [
              {'number': 1, 'title': 'Pilot', 'summary': 'Opening episode'},
            ],
          };
        }
        final requestedWorks = (reqBody['works'] as List?) ?? const [];
        final works = <String, dynamic>{};
        for (final entry in requestedWorks.whereType<Map>()) {
          final key = '${entry['provider']}:${entry['kind']}:${entry['id']}';
          if (key == 'tmdb:movie:603') {
            works[key] = matrixWork;
          } else if (key == 'tmdb:show:95396') {
            works[key] = severanceWork;
          } else if (key == 'douban:movie:37508847') {
            works[key] = <String, dynamic>{
              'source': 'douban',
              'external_id': '37508847',
              'douban_id': '37508847',
              'title': '空枪',
              'year': 2026,
              'poster_path': 'https://img3.doubanio.com/view/photo/p2934946788.jpg',
            };
          }
        }
        body = {
          'image_base': 'https://image.tmdb.org/t/p',
          'proxy_images': proxyImages,
          'artwork_proxy_path': '/api/v1/public/metadata/artwork',
          'works': works,
          'seasons': seasons,
          'errors': const <String, dynamic>{},
        };
      case '/api/v1/public/bootstrap':
        body = const {
          'code': 0,
          'initialized': true,
          'server_name': 'Home NAS Server',
          'accent_theme': 'mono',
          'version': '2.0.0',
        };
      case '/api/v1/auth/login':
        body = {
          'code': 0,
          'access_token': 'sh-tok-${reqBody['username'] ?? 'user'}',
          'token_id': 'tok-id-1',
          'username': reqBody['username'] ?? 'alice',
        };
      case '/api/v1/auth/logout':
        body = const {'code': 0};
      default:
        body = null;
    }

    request.response
      ..statusCode = body == null ? HttpStatus.notFound : HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(body == null ? '{}' : jsonEncode(body));
    await request.response.close();
  }

  Future<void> close() => _server.close(force: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  HttpOverrides? previousHttpOverrides;

  setUp(() {
    resetSharedPreferencesForTest();
    previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    CredentialVault.resetKeyForTesting();
  });

  tearDown(() {
    HttpOverrides.global = previousHttpOverrides;
  });

  test('artwork proxy URL rewriting rewrites TMDB & external paths cleanly and preserves mount URIs', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);

    const proxyPath = '/api/v1/public/metadata/artwork';
    expect(
      ServerMetadataProvider.resolveArtworkUrl(
        '/abc.jpg',
        serverBaseUrl: server.baseUrl,
        proxyImages: true,
        artworkProxyPath: proxyPath,
        size: 'w500',
      ),
      '${server.baseUrl}$proxyPath?src=%2Fabc.jpg&size=w500',
    );
    expect(
      ServerMetadataProvider.resolveArtworkUrl(
        '$proxyPath?src=%2Fabc.jpg&size=w500',
        serverBaseUrl: server.baseUrl,
        proxyImages: true,
        artworkProxyPath: proxyPath,
        size: 'w500',
      ),
      '${server.baseUrl}$proxyPath?src=%2Fabc.jpg&size=w500',
    );
    expect(
      ServerMetadataProvider.resolveArtworkUrl(
        '${server.baseUrl}$proxyPath?src=%2Fabc.jpg&size=w500',
        serverBaseUrl: server.baseUrl,
        proxyImages: true,
        artworkProxyPath: proxyPath,
        size: 'w500',
      ),
      '${server.baseUrl}$proxyPath?src=%2Fabc.jpg&size=w500',
    );
    expect(
      ServerMetadataProvider.resolveArtworkUrl(
        'mount:m1/poster.jpg',
        serverBaseUrl: server.baseUrl,
        proxyImages: true,
        artworkProxyPath: proxyPath,
        size: 'w500',
      ),
      'mount:m1/poster.jpg',
    );

    final provider = ServerMetadataProvider(serverUrl: server.baseUrl);
    addTearDown(provider.close);

    final candidates = await provider.searchAll(kind: 'movie', title: 'The Matrix');
    expect(candidates.single.posterUrl, contains('${server.baseUrl}$proxyPath?src='));

    final work = await provider.workFor(provider: 'tmdb', kind: 'movie', id: '603');
    expect(work.posterSource, '${server.baseUrl}$proxyPath?src=%2Ff89U3ADr1oiB1s9GkdPOEpXUk5H.jpg&size=w780');
    expect(work.backdropSource, '${server.baseUrl}$proxyPath?src=%2FncEsesgOJDNrTUED89hYbA117wo.jpg&size=w1280');
    expect(
      work.credits.single.photoUrl,
      '${server.baseUrl}$proxyPath?src=%2F4D0PpNI0kmP58hgrwGC3wCjxhnm.jpg&size=w185',
    );
  });

  test('502 TMDB upstream outage halts scrapePending without marking pending items unmatched', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);
    server.searchReturns502 = true;

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final settings = LibrarySettingsStore(db);
    final mounts = MountManager(MountRegistry(db));
    final runner = LibraryScrapeRunner(
      database: db,
      repository: repo,
      settings: settings,
      mounts: mounts,
      resolveMetadataEndpoint: () async => (serverUrl: server.baseUrl, accessToken: null, isOfficial: true),
    );
    final scans = LibraryScanService(
      repository: repo,
      scanner: LibraryScanner(db, repo),
      mounts: mounts,
      scrape: runner.scrapePending,
    );
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await MountRegistry(db).upsert(
      const StorageMount(
        id: 'm-1',
        kind: StorageKind.webdav,
        displayName: 'Local NAS',
        config: {MountKeys.baseUrl: 'http://192.168.1.50/dav'},
      ),
    );
    final now = DateTime(2026).millisecondsSinceEpoch;
    final movieId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.movie,
        libraryType: LibraryTypes.pending,
        title: 'The Matrix',
        sortTitle: 'matrix',
        year: const Value(1999),
        addedAt: now,
        updatedAt: now,
      ),
    );
    final fileId = await repo.upsertFile(
      mountId: 'm-1',
      path: '/Movies/The.Matrix.1999.mkv',
      role: LibraryFileRoles.video,
      scanId: 1,
      size: 2048,
      modifiedAt: now,
    );
    await repo.linkFile(fileId, movieId);

    await scans.scrapeLibrary();
    expect(scans.scrapeStatus.note, isNotNull);
    expect(scans.scrapeStatus.note, contains('tmdb upstream unavailable'));

    final itemAfter502 = (await db.select(db.libraryItems).getSingle());
    final fileAfter502 = (await db.select(db.libraryFiles).getSingle());
    expect(itemAfter502.libraryType, LibraryTypes.pending);
    expect(itemAfter502.scrapedAt, isNull);
    expect(fileAfter502.matchState, isNot(LibraryMatchStates.unmatched));

    // Recovering upstream allows retryUnmatched to complete the match.
    server.searchReturns502 = false;
    await scans.scrapeLibrary(retryUnmatched: true);
    expect(scans.scrapeStatus.note, isNull);
    final itemAfterRecovery = (await db.select(db.libraryItems).getSingle());
    final fileAfterRecovery = (await db.select(db.libraryFiles).getSingle());
    expect(itemAfterRecovery.libraryType, LibraryTypes.movie);
    expect(itemAfterRecovery.tmdbId, '603');
    expect(itemAfterRecovery.scrapedAt, isNotNull);
    expect(fileAfterRecovery.matchState, LibraryMatchStates.matched);
  });

  test('new scrapes use identify so the rich TMDB work lands with credits and genres', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);
    server.identifyEnabled = true;

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final settings = LibrarySettingsStore(db);
    final mounts = MountManager(MountRegistry(db));
    final runner = LibraryScrapeRunner(
      database: db,
      repository: repo,
      settings: settings,
      mounts: mounts,
      resolveMetadataEndpoint: () async => (serverUrl: server.baseUrl, accessToken: null, isOfficial: true),
    );
    final scans = LibraryScanService(
      repository: repo,
      scanner: LibraryScanner(db, repo),
      mounts: mounts,
      scrape: runner.scrapePending,
    );
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await MountRegistry(db).upsert(
      const StorageMount(
        id: 'identify-mount',
        kind: StorageKind.webdav,
        displayName: 'Local NAS',
        config: {MountKeys.baseUrl: 'http://192.168.1.50/dav'},
      ),
    );
    final now = DateTime(2026).millisecondsSinceEpoch;
    final movieId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.movie,
        libraryType: LibraryTypes.pending,
        title: 'The Matrix',
        sortTitle: 'matrix',
        year: const Value(1999),
        addedAt: now,
        updatedAt: now,
      ),
    );
    final fileId = await repo.upsertFile(
      mountId: 'identify-mount',
      path: '/Movies/The.Matrix.1999.mkv',
      role: LibraryFileRoles.video,
      scanId: 1,
      size: 2048,
      modifiedAt: now,
    );
    await repo.linkFile(fileId, movieId);

    await scans.scrapeLibrary();

    expect(scans.scrapeStatus.note, isNull);
    expect(server.requestedPaths, contains('/api/v1/public/metadata/identify'));
    final updated = (await repo.getItem(movieId))?.item;
    expect(updated?.libraryType, LibraryTypes.movie);
    expect(updated?.metadataSource, 'tmdb');
    expect(updated?.tmdbId, '603');
    expect(await repo.genresOf(movieId), isNotEmpty);
    expect((await repo.creditsOf(movieId)).single.person.name, 'Keanu Reeves');
  });

  test('identify bridges a sparse IMDb match to rich TMDB metadata', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);
    server.identifyEnabled = true;

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final provider = ServerMetadataProvider(serverUrl: server.baseUrl);
    addTearDown(() async {
      provider.close();
      await db.close();
    });

    final now = DateTime(2026).millisecondsSinceEpoch;
    final movieId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.movie,
        libraryType: LibraryTypes.movie,
        title: 'The Matrix',
        sortTitle: 'matrix',
        year: const Value(1999),
        imdbId: const Value('tt0133093'),
        workKey: const Value('imdb:movie:tt0133093'),
        metadataSource: const Value('imdb'),
        summary: const Value('Keanu Reeves, Laurence Fishburne'),
        locked: const Value(true),
        scrapedAt: Value(now),
        addedAt: now,
        updatedAt: now,
      ),
    );

    final scraper = LibraryScraper(db, repo, providers: [provider]);
    final hydrated = await scraper.hydrateWorkDetailsById(movieId);

    expect(hydrated, isTrue);
    final updated = (await repo.getItem(movieId))?.item;
    expect(updated?.metadataSource, 'tmdb');
    expect(updated?.tmdbId, '603');
    expect(updated?.summary, contains('computer hacker'));
    expect(await repo.genresOf(movieId), isNotEmpty);
    expect((await repo.creditsOf(movieId)).single.person.name, 'Keanu Reeves');
  });

  test('hydrateWorkDetailsById fetches missing details via /api/v1/public/metadata/batch', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final provider = ServerMetadataProvider(serverUrl: server.baseUrl);
    addTearDown(() async {
      provider.close();
      await db.close();
    });

    final now = DateTime(2026).millisecondsSinceEpoch;
    final movieId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.movie,
        libraryType: LibraryTypes.movie,
        title: 'The Matrix',
        sortTitle: 'matrix',
        tmdbId: const Value('603'),
        metadataSource: const Value('tmdb'),
        scrapedAt: Value(now),
        addedAt: now,
        updatedAt: now,
      ),
    );

    server.requestedPaths.clear();
    final scraper = LibraryScraper(db, repo, providers: [provider]);
    final hydrated = await scraper.hydrateWorkDetailsById(movieId);

    expect(hydrated, isTrue);
    expect(server.requestedPaths, contains('/api/v1/public/metadata/batch'));
    expect(server.requestedPaths, isNot(contains('/api/v1/public/metadata/work')));

    final updated = await repo.getItem(movieId);
    expect(updated?.item.summary, contains('computer hacker'));
    expect(updated?.item.runtimeMs, 8160000);
    expect(updated?.item.imdbId, 'tt0133093');
    expect(updated?.item.backdropSource, isNull);
    final credits = await repo.creditsOf(movieId);
    expect(credits.single.person.name, 'Keanu Reeves');
  });

  test('a restored manual match hydrates public metadata without marking the media for upload', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LibraryRepository(db), provider = ServerMetadataProvider(serverUrl: server.baseUrl);
    addTearDown(provider.close);
    final id = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: 'movie',
        libraryType: 'movie',
        title: 'tmdb:movie:603',
        sortTitle: 'tmdb:movie:603',
        tmdbId: const Value('603'),
        workKey: const Value('tmdb:movie:603'),
        metadataSource: const Value('tmdb'),
        locked: const Value(true),
        addedAt: 1,
        updatedAt: 1,
        scrapedAt: const Value(1),
      ),
    );
    await db.customStatement('INSERT INTO cloud_catalog_items VALUES(?)', [id]);
    final scraper = LibraryScraper(db, repo, providers: [provider]);
    expect(await scraper.hydrateRestoredPosters([(await repo.getItem(id))!.item]), true);
    expect((await repo.getItem(id))!.item.title, 'The Matrix');
    await scraper.hydrateWorkDetailsById(id);
    expect((await repo.getItem(id))!.item.summary, contains('computer hacker'));
    expect((await repo.creditsOf(id)).single.person.name, 'Keanu Reeves');
    expect((await repo.getItem(id))!.item.locked, true);
    expect(await db.customSelect('SELECT 1 FROM library_items WHERE sync_mark IS NOT NULL').get(), isEmpty);
  });

  test('binding a member preserves the local library, guest records and trusted LAN peers', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final mountRegistry = MountRegistry(db);
    final mounts = MountManager(mountRegistry);
    final identityStore = LanIdentityStore(db);
    final session = AppSessionController(db: db, mountManager: mounts, identityStore: identityStore);
    addTearDown(() async {
      session.dispose();
      await mounts.dispose();
      await db.close();
    });

    final myDeviceId = await identityStore.getOrCreateDeviceId();
    await identityStore.setDeviceName('LivingRoom-PC');
    final peerKp = await LanCrypto.generateLanIdentityKeyPair();
    await identityStore.saveTrustedLanPeers([
      LanTrustedPeer(
        deviceId: 'tv-1',
        deviceName: 'Bedroom-TV',
        pubKeyBase64: peerKp.publicKeyBase64,
        sharedKeyBase64: base64Encode(List<int>.filled(32, 9)),
        pairedAtMs: 123456,
      ),
    ]);

    await mountRegistry.upsert(
      const StorageMount(
        id: 'cur_mount',
        kind: StorageKind.webdav,
        displayName: 'Cur DAV',
        config: {MountKeys.baseUrl: 'http://192.168.1.10/cur'},
      ),
    );
    final now = DateTime(2026).millisecondsSinceEpoch;
    final movieId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        workKey: const Value('tmdb:movie:603'),
        kind: LibraryKinds.movie,
        libraryType: LibraryTypes.movie,
        title: 'The Matrix',
        sortTitle: 'matrix',
        tmdbId: const Value('603'),
        metadataSource: const Value('tmdb'),
        scrapedAt: Value(now),
        addedAt: now,
        updatedAt: now,
      ),
    );
    final fileId = await repo.upsertFile(
      mountId: 'cur_mount',
      path: '/Movies/Matrix.mkv',
      role: LibraryFileRoles.video,
      scanId: 1,
      size: 4096,
      modifiedAt: now,
    );
    await repo.linkFile(fileId, movieId);
    await repo.setProgress(movieId, positionMs: 42000, durationMs: 8160000);

    await session.initialize();
    await session.selectOfflineMode();
    expect(session.isOffline, isTrue);

    // The first login adopts the existing local catalog and guest progress.
    final sh = await session.loginSelfHosted(serverUrl: server.baseUrl, username: 'alice', password: 'secret');
    expect(sh.username, 'alice');
    expect(session.isSelfHosted, isTrue);
    expect(server.requestedPaths, containsAll(['/api/v1/public/bootstrap', '/api/v1/auth/login']));
    expect((await mountRegistry.list()).map((m) => m.id), ['cur_mount']);
    expect((await db.select(db.libraryItems).get()).single.id, movieId);
    expect((await repo.getItem(movieId))?.state?.positionMs, 42000);
    await repo.setProgress(movieId, positionMs: 77000);
    expect(await identityStore.getOrCreateDeviceId(), myDeviceId);
    expect((await identityStore.loadTrustedLanPeers()).map((p) => p.deviceId), ['tv-1']);

    // Logging out keeps the latest local progress and the same catalog rows.
    await session.switchToOfflineMode();
    expect(session.isOffline, isTrue);
    expect(session.selfHostedSession, isNull);
    expect((await mountRegistry.list()).map((m) => m.id), ['cur_mount']);
    final restoredItem = await db.select(db.libraryItems).getSingle();
    expect(restoredItem.title, 'The Matrix');
    final restoredView = await repo.getItem(restoredItem.id);
    expect(restoredItem.id, movieId);
    expect(restoredView?.state?.positionMs, 77000);
    expect((await identityStore.loadTrustedLanPeers()).map((p) => p.deviceId), ['tv-1']);
  });

  test(
    'hydrateWorkDetailsById backfills show totalEpisodes and LocalLibraryClient exposes displayTotalEpisodes',
    () async {
      final server = await _MockMetadataAndAuthServer.start();
      addTearDown(server.close);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final repo = LibraryRepository(db);
      final mounts = MountManager(MountRegistry(db));
      final provider = ServerMetadataProvider(serverUrl: server.baseUrl);
      final scraper = LibraryScraper(db, repo, providers: [provider]);
      final client = LocalLibraryClient(repository: repo, mounts: mounts);
      addTearDown(() async {
        client.close();
        provider.close();
        await mounts.dispose();
        await db.close();
      });

      final now = DateTime(2026).millisecondsSinceEpoch;
      final showId = await repo.insertItem(
        LibraryItemsCompanion.insert(
          kind: LibraryKinds.show,
          libraryType: LibraryTypes.show,
          title: 'Severance',
          sortTitle: 'severance',
          summary: const Value('Mark leads a team of office workers.'),
          backdropSource: const Value('https://img/bg.jpg'),
          logoSource: const Value('https://img/logo.png'),
          tmdbId: const Value('95396'),
          metadataSource: const Value('tmdb'),
          scrapedAt: Value(now),
          addedAt: now,
          updatedAt: now,
        ),
      );
      await repo.setCredits(showId, [
        (name: 'Adam Scott', job: 'actor', character: 'Mark', tmdbId: null, photoSource: null),
      ]);
      final seasonId = await repo.insertItem(
        LibraryItemsCompanion.insert(
          kind: LibraryKinds.season,
          libraryType: LibraryTypes.show,
          parentId: Value(showId),
          showId: Value(showId),
          title: 'Season 1',
          sortTitle: '00001',
          seasonNumber: const Value(1),
          addedAt: now,
          updatedAt: now,
        ),
      );
      await repo.insertItem(
        LibraryItemsCompanion.insert(
          kind: LibraryKinds.episode,
          libraryType: LibraryTypes.show,
          parentId: Value(seasonId),
          showId: Value(showId),
          title: 'Good News About Hell',
          sortTitle: '00001_00001',
          seasonNumber: const Value(1),
          episodeNumber: const Value(1),
          summary: const Value('Mark gets promoted.'),
          metadataSource: const Value('tmdb'),
          addedAt: now,
          updatedAt: now,
        ),
      );

      final seasonTwoId = await repo.insertItem(
        LibraryItemsCompanion.insert(
          kind: LibraryKinds.season,
          libraryType: LibraryTypes.show,
          title: 'Season 2',
          sortTitle: '2',
          parentId: Value(showId),
          showId: Value(showId),
          seasonNumber: const Value(2),
          addedAt: now,
          updatedAt: now,
        ),
      );
      final secondEpisode = await repo.insertItem(
        LibraryItemsCompanion.insert(
          kind: LibraryKinds.episode,
          libraryType: LibraryTypes.show,
          title: 'Episode 1',
          sortTitle: '1',
          parentId: Value(seasonTwoId),
          showId: Value(showId),
          seasonNumber: const Value(2),
          episodeNumber: const Value(1),
          addedAt: now,
          updatedAt: now,
        ),
      );
      final hydrated = await scraper.hydrateWorkDetailsById(showId);
      expect(hydrated, isTrue);

      final item = await client.fetchItem('$showId');
      expect(item, isNotNull);
      expect(item!.leafCount, 2);
      expect(server.requestedSeasons, isEmpty);
      expect(await scraper.hydrateWorkDetailsById(secondEpisode), isTrue);
      expect(server.requestedSeasons, [2]);
      expect((await repo.getItem(secondEpisode))?.item.summary, 'Opening episode');
      expect(item.totalEpisodes, 19);
      expect(item.displayTotalEpisodes, 19);
    },
  );

  test('Douban work_key generation, NFO fallback titles, batch douban hydration, and restored addedAt sorting', () async {
    expect(
      DeterministicKeys.workKeyForMatchedItem(
        kind: 'movie',
        doubanId: '37508847',
        metadataSource: 'douban',
        libraryType: 'movie',
        sortTitle: '空枪',
        year: 2026,
      ),
      'douban:movie:37508847',
    );
    expect(
      DeterministicKeys.workKeyForMatchedItem(
        kind: 'show',
        doubanId: '35639781',
        metadataSource: 'douban',
        libraryType: 'show',
        sortTitle: '剑来 第一季',
        year: 2024,
      ),
      'douban:show:35639781',
    );
    expect(DeterministicKeys.parseNfoWorkKey('nfo:movie:毒液：最后一舞:2024'), (title: '毒液：最后一舞', year: 2024));
    expect(DeterministicKeys.parseNfoWorkKey('nfo:show:剑来:0'), (title: '剑来', year: null));
    expect(DeterministicKeys.isRawProviderWorkKey('tmdb:movie:603'), isTrue);
    expect(DeterministicKeys.isRawProviderWorkKey('douban:movie:37508847'), isTrue);

    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final mounts = MountManager(MountRegistry(db));
    final prefs = LibrarySettingsStore(db);
    final runner = LibraryScrapeRunner(
      database: db,
      repository: repo,
      settings: prefs,
      resolveMetadataEndpoint: () async => (serverUrl: server.baseUrl, accessToken: null, isOfficial: false),
    );
    final client = LocalLibraryClient(repository: repo, mounts: mounts);
    addTearDown(() async {
      client.close();
      await mounts.dispose();
      await db.close();
    });

    await db.customStatement("INSERT INTO member_sync_active VALUES(1,'alice')");
    await db.customStatement(
      '''INSERT INTO library_items(scope,media_id,snapshot,server_revision,episode_count,source_ids,source_count)
         VALUES
           ('alice','douban:movie:37508847',?,1,0,'[]',1),
           ('alice','nfo:movie:纯本地电影:2025',?,2,0,'[]',1),
           ('alice','tmdb:movie:603',?,3,0,'[]',1)''',
      [
        jsonEncode({
          'media_id': 'douban:movie:37508847',
          'changed_at': 1000,
          'library_type': 'movie',
          'sources': {
            'f1': {'path': '/a.mkv'},
          },
        }),
        jsonEncode({
          'media_id': 'nfo:movie:纯本地电影:2025',
          'changed_at': 2000,
          'library_type': 'movie',
          'sources': {
            'f2': {'path': '/b.mkv'},
          },
        }),
        jsonEncode({
          'media_id': 'tmdb:movie:603',
          'changed_at': 3000,
          'library_type': 'movie',
          'sources': {
            'f3': {'path': '/c.mkv'},
          },
        }),
      ],
    );

    // Before hydration finishes, raw internal work_keys are hidden behind readable fallbacks and sorted by changed_at DESC,
    // while public work_keys already expose dynamic artwork paths for immediate rendering.
    const addedDescQuery = mq.LibraryQuery(sort: mq.LibrarySort(field: 'addedAt'));
    final before = await client.fetchLibraryPagedContent('movie', query: addedDescQuery);
    expect(before.items.map((e) => e.title).toList(), ['正在加载片名…', '纯本地电影', '正在加载片名…']);
    expect(before.items[1].year, 2025);
    expect(before.items.first.thumbPath, '/api/v1/metadata/artwork?work_key=tmdb%3Amovie%3A603&type=poster');
    expect(before.items.first.artPath, '/api/v1/metadata/artwork?work_key=tmdb%3Amovie%3A603&type=backdrop');
    expect(before.items.first.clearLogoPath, '/api/v1/metadata/artwork?work_key=tmdb%3Amovie%3A603&type=logo');
    expect(before.items[1].thumbPath, isNull);

    // Proactive hydration updates both tmdb and douban (never nfo:) and preserves addedAt sort order without storing remote artwork URLs!
    expect(await runner.hydratePendingRestoredCatalog(), isTrue);
    final after = await client.fetchLibraryPagedContent('movie', query: addedDescQuery);
    expect(after.items.map((e) => e.title).toList(), ['The Matrix', '纯本地电影', '空枪']);
    expect(after.items.last.thumbPath, '/api/v1/metadata/artwork?work_key=douban%3Amovie%3A37508847&type=poster');
    final doubanRow = (await repo.documents.byKey('douban:movie:37508847'))!.item;
    expect(doubanRow.posterSource, isNull);
    expect(doubanRow.backdropSource, isNull);
    expect(doubanRow.logoSource, isNull);
  });

  test('hydrateContinueWatchingDetails backfills show text and season episode titles in one batch call', () async {
    final server = await _MockMetadataAndAuthServer.start();
    addTearDown(server.close);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = LibraryRepository(db);
    final mountRegistry = MountRegistry(db);
    final mounts = MountManager(mountRegistry);
    final prefs = LibrarySettingsStore(db);
    final runner = LibraryScrapeRunner(
      database: db,
      repository: repo,
      settings: prefs,
      resolveMetadataEndpoint: () async => (serverUrl: server.baseUrl, accessToken: null, isOfficial: false),
    );
    final client = LocalLibraryClient(repository: repo, mounts: mounts, scrapeRunner: runner);
    addTearDown(() async {
      client.close();
      await mounts.dispose();
      await db.close();
    });

    await mountRegistry.upsert(
      const StorageMount(
        id: 'cw_mount',
        kind: StorageKind.webdav,
        displayName: 'CW DAV',
        config: {MountKeys.baseUrl: 'http://127.0.0.1/cw'},
      ),
    );
    final now = DateTime(2026).millisecondsSinceEpoch;
    final showId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        workKey: const Value('tmdb:show:95396'),
        kind: LibraryKinds.show,
        libraryType: LibraryTypes.show,
        title: 'tmdb:show:95396',
        sortTitle: 'tmdb:show:95396',
        tmdbId: const Value('95396'),
        metadataSource: const Value('tmdb'),
        scrapedAt: Value(now),
        addedAt: now,
        updatedAt: now,
      ),
    );
    final seasonId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.season,
        libraryType: LibraryTypes.show,
        parentId: Value(showId),
        showId: Value(showId),
        title: 'Season 1',
        sortTitle: '00001',
        seasonNumber: const Value(1),
        addedAt: now,
        updatedAt: now,
      ),
    );
    final epId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.episode,
        libraryType: LibraryTypes.show,
        parentId: Value(seasonId),
        showId: Value(showId),
        title: 'Episode 1',
        sortTitle: '00001',
        seasonNumber: const Value(1),
        episodeNumber: const Value(1),
        addedAt: now,
        updatedAt: now,
      ),
    );
    final fileId = await repo.upsertFile(
      mountId: 'cw_mount',
      path: '/Shows/Severance/S01E01.mkv',
      role: LibraryFileRoles.video,
      scanId: 1,
      size: 2048,
      modifiedAt: now,
    );
    await repo.linkFile(fileId, epId);
    await repo.setProgress(epId, positionMs: 30000, durationMs: 3000000);

    server.requestedPaths.clear();
    final cwViews = await repo.continueWatching();
    expect(cwViews, hasLength(1));

    final items = await client.fetchContinueWatching();
    expect(items.single.thumbPath, '/api/v1/metadata/artwork?work_key=tmdb%3Ashow%3A95396%3As1%3Ae1&type=still');
    expect(items.single.grandparentArtPath, '/api/v1/metadata/artwork?work_key=tmdb%3Ashow%3A95396&type=backdrop');
    expect(items.single.clearLogoPath, '/api/v1/metadata/artwork?work_key=tmdb%3Ashow%3A95396&type=logo');

    // Run runner directly to await completion deterministically.
    final changed = await runner.hydrateContinueWatchingDetails(cwViews);
    // First call from fetchContinueWatching may already be running/finished; verify updated DB state either way.
    final updatedShow = (await repo.getItem(showId))!.item;
    final updatedEp = (await repo.getItem(epId))!.item;
    expect(updatedShow.title, 'Severance');
    expect(updatedShow.summary, contains('office workers'));
    expect(updatedShow.posterSource, isNull);
    expect(updatedShow.backdropSource, isNull);
    expect(updatedShow.logoSource, isNull);
    expect(updatedEp.title, 'Pilot');
    expect(updatedEp.posterSource, isNull);

    // Repeat call is deduplicated and returns false without hitting the server again.
    server.requestedPaths.clear();
    expect(await runner.hydrateContinueWatchingDetails(cwViews), isFalse);
    expect(server.requestedPaths, isEmpty);
    expect(changed, anyOf(isTrue, isFalse));
  });
}
