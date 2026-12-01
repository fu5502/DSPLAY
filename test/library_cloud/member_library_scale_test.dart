import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show ApplyInterceptor, QueryExecutor, QueryInterceptor, Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/library/local_library_client.dart';
import 'package:ttplay/library_cloud/cloud_api_client.dart';
import 'package:ttplay/library_cloud/member_library_sync.dart';
import 'package:ttplay/services/credential_vault.dart';
import 'package:ttplay/services/playback_initialization_types.dart';
import 'package:ttplay/session/app_session_controller.dart';
import 'package:ttplay/storage/mount_manager.dart';
import 'package:ttplay/storage/mount_registry.dart';
import 'package:ttplay/storage/storage_mount.dart';

import '../test_helpers/prefs.dart';

const _episodesPerShow = 25;
const _filesPerShow = _episodesPerShow * 2;

int _showCount(int files) => (files + _filesPerShow - 1) ~/ _filesPerShow;

class _Reads extends QueryInterceptor {
  int files = 0,
      documentReads = 0,
      dirtyWorks = 0,
      stagedSources = 0,
      projectedFiles = 0,
      linkChecks = 0,
      scanTableSelects = 0,
      rowsReturned = 0,
      documentBytes = 0;
  String? shelfSql;
  List<Object?> shelfArgs = [];
  final mediaIds = <String>{};
  void reset() {
    files = documentReads = dirtyWorks = stagedSources = projectedFiles = linkChecks = scanTableSelects = rowsReturned =
        documentBytes = 0;
    mediaIds.clear();
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    final rows = await executor.runSelect(statement, args);
    rowsReturned += rows.length;
    if (statement.contains('library_files')) scanTableSelects++;
    if (statement.contains('FROM member_media_observed a LEFT JOIN member_media_links')) linkChecks += rows.length;
    if (statement.contains('SELECT r.* FROM roots r')) {
      shelfSql = statement;
      shelfArgs = List.of(args);
    }
    if (statement.contains('SELECT media_id,edit FROM member_local_media_sources')) files += rows.length;
    if (statement.contains('SELECT media_id,sync_mark,pending')) {
      dirtyWorks += rows.length;
      for (final row in rows) {
        stagedSources += (jsonDecode(row['pending'] as String) as Map).length;
      }
    }
    if (statement.contains('FROM member_media_observed a JOIN library_files f')) projectedFiles += rows.length;
    if (statement.contains('SELECT snapshot AS document,server_revision')) {
      documentReads += rows.length;
      mediaIds.add(args.last as String);
      for (final row in rows) {
        documentBytes += utf8.encode(row['document'] as String).length;
      }
    }
    return rows;
  }
}

// Count actual HTTP body bytes before transparent gzip decoding. Headers and TLS are excluded.
class _Traffic extends http.BaseClient {
  final io = IOClient(HttpClient()..autoUncompress = false);
  int gets = 0, posts = 0, up = 0, down = 0, records = 0;
  Duration delay = Duration.zero;
  void Function(Uri)? onGet;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.headers['accept-encoding'] = 'gzip';
    if (delay != Duration.zero) await Future<void>.delayed(delay);
    if (request.method == 'POST') {
      posts++;
      final body = (request as http.Request).bodyBytes;
      up += body.length;
      records += (jsonDecode(utf8.decode(body))['items'] as List).length;
    } else {
      gets++;
      onGet?.call(request.url);
    }
    final response = await io.send(request);
    final bytes = await response.stream.toBytes();
    down += bytes.length;
    final decoded = response.headers['content-encoding'] == 'gzip' ? gzip.decode(bytes) : bytes;
    return http.StreamedResponse(Stream.value(decoded), response.statusCode, contentLength: decoded.length);
  }

  @override
  void close() => io.close();
}

class _Device {
  _Device(File file) : reads = _Reads(), traffic = _Traffic() {
    final executor = NativeDatabase.createInBackground(
      file,
      setup: (sql) {
        final writes = <String, int>{};
        sql.updatesSync.listen((u) {
          final k = '${u.tableName}.${u.kind.name}';
          writes[k] = (writes[k] ?? 0) + 1;
        });
        sql.createFunction(
          functionName: 'benchmark_writes',
          function: (_) {
            final result = jsonEncode(writes);
            writes.clear();
            return result;
          },
        );
      },
    );
    db = AppDatabase.forTesting(executor.interceptWith(reads));
    mounts = MountManager(MountRegistry(db));
    session = AppSessionController(db: db, mountManager: mounts);
  }

  final _Reads reads;
  final _Traffic traffic;
  late final AppDatabase db;
  late final MountManager mounts;
  late final AppSessionController session;
  late MemberLibrarySync sync;
  late CloudApiClient api;

  Future<void> login(String url, String user, {bool register = false}) async {
    const password = 'Local-Benchmark-3413';
    final auth = register
        ? await session.registerSelfHosted(serverUrl: url, username: user, password: password)
        : await session.loginSelfHosted(serverUrl: url, username: user, password: password);
    api = CloudApiClient(baseUrl: url, accessToken: auth.accessToken, httpClient: traffic);
    sync = MemberLibrarySync(
      db,
      mounts,
      api,
      auth.scopeKey,
      register ? 'source' : 'reader',
      base64Decode(auth.masterKeyB64!),
    );
  }

  Future<void> dispose() async {
    session.dispose();
    await mounts.dispose();
    await db.close();
    traffic.close();
  }

  Future<void> measure(int n, String phase, {int? expectedUploads}) async {
    await db.customSelect('SELECT benchmark_writes()').get();
    reads.reset();
    traffic.gets = traffic.posts = traffic.up = traffic.down = traffic.records = 0;
    final timer = Stopwatch()..start();
    var rss = ProcessInfo.currentRss;
    final sample = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = ProcessInfo.currentRss;
      if (current > rss) rss = current;
    });
    final progress = Timer.periodic(const Duration(seconds: 30), (_) {
      stdout.writeln(
        'SCALE progress $n $phase ${timer.elapsed.inSeconds}s GET=${traffic.gets} POST=${traffic.posts} visited=${reads.files}',
      );
    });
    try {
      await sync.run();
    } finally {
      timer.stop();
      progress.cancel();
      sample.cancel();
    }
    final writes =
        jsonDecode((await db.customSelect('SELECT benchmark_writes() AS counts').getSingle()).read<String>('counts'))
            as Map;
    if (phase == 'restore_B') {
      expect(writes['library_items.insert'], _showCount(n));
      expect(
        writes.keys.where(
          (k) => [
            'library_catalog_entries',
            'library_files',
            'member_media_links',
            'member_media_observed',
          ].any((t) => k.toString().startsWith('$t.')),
        ),
        isEmpty,
      );
    }
    stdout.writeln(
      'SCALE result ${jsonEncode({'writes': writes, 'files': n, 'phase': phase, 'ms': timer.elapsedMilliseconds, 'gets': traffic.gets, 'posts': traffic.posts, 'uploadBytes': traffic.up, 'downloadBytes': traffic.down, 'uploadRecords': traffic.records, 'visitedFiles': reads.files, 'dirtyWorks': reads.dirtyWorks, 'stagedSourcesRead': reads.stagedSources, 'observedFileRowsRead': reads.projectedFiles, 'sourceLinksChecked': reads.linkChecks, 'distinctMedia': reads.mediaIds.length, 'documentReads': reads.documentReads, 'documentReadBytes': reads.documentBytes, 'selectRows': reads.rowsReturned, 'processSampledRss': rss})}',
    );
    if (expectedUploads != null) expect(traffic.records, expectedUploads);
    if (expectedUploads == 0) expect(traffic.posts, 0);
    if (phase == 'restore_B') expect(writes['library_items.update'], isNull);
    if (phase == 'delta_B' || phase == 'episode_B') expect(writes['library_items.update'], 1);
    if (phase.startsWith('idle_')) expect(writes, isEmpty);
  }
}

Future<void> _seed(AppDatabase db, int n) async {
  // Each episode has two distinct Quark versions.
  final shows = _showCount(n), episodes = (n + 1) ~/ 2;
  const seq = 'WITH RECURSIVE seq(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM seq WHERE i < ?)';
  await db.transaction(() async {
    await db.customStatement(
      '''$seq INSERT INTO library_catalog_entries(id,kind,work_key,library_type,title,sort_title,tmdb_id,added_at,updated_at)
       SELECT i,'show','tmdb:show:'||i,'show','Series '||i,'series '||i,CAST(i AS TEXT),1,1 FROM seq''',
      [shows],
    );
    await db.customStatement(
      '''$seq INSERT INTO library_catalog_entries(id,kind,work_key,library_type,title,sort_title,parent_id,show_id,season_number,added_at,updated_at)
       SELECT i+?,'season','tmdb:show:'||i||':s1','show','Season 1','season 1',i,i,1,1,1 FROM seq''',
      [shows, shows],
    );
    await db.customStatement(
      '''$seq INSERT INTO library_catalog_entries(id,kind,work_key,library_type,title,sort_title,parent_id,show_id,season_number,episode_number,added_at,updated_at)
       SELECT i+?,'episode','tmdb:show:'||((i-1)/$_episodesPerShow+1)||':s1:e'||((i-1)%$_episodesPerShow+1),'show','Episode '||i,'episode '||i,
       (i-1)/$_episodesPerShow+1+?,(i-1)/$_episodesPerShow+1,1,(i-1)%$_episodesPerShow+1,1,1 FROM seq''',
      [episodes, 2 * shows, shows],
    );
    await db.customStatement(
      '''$seq INSERT INTO library_files(id,mount_id,path,remote_id,file_key,role,work_key,item_id,match_state,size,version_label,added_at)
       SELECT i,'quark','/Shows/Series '||((i-1)/$_filesPerShow+1)||'/Episode.'||i||'.mkv','fid-'||i,'local-'||i,'video',
       'tmdb:show:'||((i-1)/$_filesPerShow+1),(i+1)/2+?,'matched',4294967296+i,CASE WHEN i%2=0 THEN '2160p' ELSE '1080p' END,1 FROM seq''',
      [n, 2 * shows],
    );
  });
}

Future<void> _verifyInterruptedRestore(Directory tmp, String url, String user, int n) async {
  final file = File('${tmp.path}/interrupted.db');
  final before = _Device(file);
  int? interruptedAfter;
  try {
    await before.login(url, user);
    before.traffic.onGet = (uri) {
      if (before.traffic.gets == 2) {
        interruptedAfter = int.parse(uri.queryParameters['after']!);
        throw const SocketException('Simulated disconnection');
      }
    };
    await expectLater(before.sync.run(), throwsA(isA<SocketException>()));
    expect(interruptedAfter, greaterThan(0));
    await before.sync.close();
    before.api.close();
  } finally {
    await before.dispose();
  }

  final resumed = _Device(file);
  try {
    await resumed.login(url, user);
    int? resumedAfter;
    resumed.traffic.onGet = (uri) => resumedAfter ??= int.parse(uri.queryParameters['after']!);
    await resumed.measure(n, 'interrupted_restore', expectedUploads: 0);
    expect(resumedAfter, interruptedAfter);
    await _verifyRestored(resumed, n);
    stdout.writeln('SCALE resume interruptedAfter=$interruptedAfter resumedAfter=$resumedAfter');
    await resumed.sync.close();
    resumed.api.close();
  } finally {
    await resumed.dispose();
  }
}

Future<void> _verifyRestored(_Device device, int n) async {
  final db = device.db, repo = LibraryRepository(db);
  final totals = await db
      .customSelect(
        'SELECT COUNT(*) AS works,SUM(source_count) AS files,SUM(episode_count) AS episodes FROM library_items',
      )
      .getSingle();
  expect(totals.read<int>('works'), _showCount(n));
  expect(totals.read<int>('files'), n);
  expect(totals.read<int>('episodes'), (n + 1) ~/ 2);
  final filesInMain = await db.customSelect("SELECT name FROM main.sqlite_schema WHERE name='library_files'").get();
  expect(filesInMain, isEmpty);
  final storage = await db.customSelect('PRAGMA database_list').get();
  final scan = storage.singleWhere((r) => r.read<String>('name') == 'scan');
  expect(File(scan.read<String>('file')).existsSync(), isTrue);
  expect((await db.customSelect('SELECT count(*) AS n FROM scan.library_files').getSingle()).read<int>('n'), 0);
  expect(await db.select(db.libraryFiles).get(), isEmpty);
  expect(await db.select(db.libraryItems).get(), isEmpty);
  final beforeBrowsing = device.reads.scanTableSelects;
  final page = await repo.queryTitles(const LibraryQuery(libraryType: 'show', limit: 5));
  expect(page.total, _showCount(n));
  final plan = await db
      .customSelect(
        'EXPLAIN QUERY PLAN ${device.reads.shelfSql!}',
        variables: [
          for (final arg in device.reads.shelfArgs)
            if (arg is int) Variable.withInt(arg) else Variable.withString(arg as String),
        ],
      )
      .get();
  expect(plan.map((r) => r.read<String>('detail')).join(' '), contains('idx_media_shelf'));
  final actual = await db
      .customSelect("SELECT COUNT(*) AS n FROM library_items,json_tree(document) j WHERE j.key='path'")
      .getSingle();
  expect(actual.read<int>('n'), n);
  final client = LocalLibraryClient(repository: repo, mounts: device.mounts);
  final seasons = await client.fetchChildren('${page.items.first.item.id}');
  final episodes = await client.fetchChildren(seasons.single.id);
  final detail = await client.fetchItem(episodes.first.id);
  expect(detail!.mediaVersions, hasLength(2));
  await expectLater(
    client.getPlaybackInitialization(PlaybackInitializationOptions(metadata: detail, selectedMediaIndex: 0)),
    throwsA(isA<PlaybackException>().having((e) => e.message, 'message', contains('授权'))),
  );
  expect(
    device.reads.scanTableSelects,
    beforeBrowsing,
    reason: "The catalog, episode details and playback must use the document",
  );
  expect(await db.select(db.libraryFiles).get(), isEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = Platform.environment['TTPLAY_TEST_MEMBER_SERVER'];
  final sizes = Platform.environment['TTPLAY_TEST_LIBRARY_SCALE'];
  for (final n in (sizes ?? '10000').split(',').map(int.parse)) {
    test(
      'account media library scale $n',
      () async {
        final previous = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = previous);
        resetSharedPreferencesForTest();
        CredentialVault.resetKeyForTesting();
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        final tmp = await Directory.systemTemp.createTemp('ttplay-media-scale-');
        addTearDown(() => tmp.delete(recursive: true));
        final a = _Device(File('${tmp.path}/a.db')), b = _Device(File('${tmp.path}/b.db'));
        addTearDown(a.dispose);
        addTearDown(b.dispose);
        await a.mounts.registry.upsert(
          const StorageMount(
            id: 'quark',
            kind: StorageKind.quark,
            displayName: 'Quark',
            secrets: {'verifiedAccountUid': 'scale-uid'},
          ),
        );
        await _seed(a.db, n);
        final user = 'scale_$n';
        await a.login(url!, user, register: true);
        await a.measure(n, 'initial_A');
        await b.login(url, user);
        await b.measure(n, 'restore_B', expectedUploads: 0);
        await _verifyRestored(b, n);
        await b.sync.close();
        b.api.close();
        await b.session.selectOfflineMode();
        await b.login(url, user);
        await b.measure(n, 'relogin_B', expectedUploads: 0);
        final id = n ~/ 2;
        Future<void> change(int size) => a.db.customStatement('UPDATE library_files SET size=? WHERE id=?', [size, id]);
        Future<void> checkSize(int size) async {
          final wk = 'tmdb:show:${(id - 1) ~/ _filesPerShow + 1}';
          final repo = LibraryRepository(b.db), ep = ((id - 1) ~/ 2) % _episodesPerShow + 1;
          final item = (await repo.documents.byKey('$wk:s1:e$ep')) ?? (await repo.documents.byKey('$wk:s1:e51'))!;
          final file = (await repo.versionsOf(item.item.id)).singleWhere((f) => f.remoteId == 'fid-$id');
          expect(file.size, size);
        }

        await change(7000000001);
        await a.measure(n, 'delta_A', expectedUploads: 1);
        expect(a.reads.files, 0);
        expect(a.reads.stagedSources, 1);
        expect(a.reads.linkChecks, 1);
        expect(a.reads.mediaIds, hasLength(1));
        await b.measure(n, 'delta_B', expectedUploads: 0);
        await checkSize(7000000001);
        // One manual episode correction moves both versions in the same work.
        final editTime = Stopwatch()..start();
        await a.db.customStatement(
          """UPDATE library_catalog_entries SET work_key=substr(work_key,1,instr(work_key,':e'))||'e51',
             episode_number=51,locked=1 WHERE id=(SELECT item_id FROM library_files WHERE id=?)""",
          [id],
        );
        editTime.stop();
        stdout.writeln('SCALE local episode edit: ${editTime.elapsedMicroseconds} us');
        await a.measure(n, 'episode_A', expectedUploads: 1);
        expect(a.reads.stagedSources, 2);
        expect(a.reads.linkChecks, 2);
        expect(a.reads.mediaIds, hasLength(1));
        await b.measure(n, 'episode_B', expectedUploads: 0);
        final repo = LibraryRepository(b.db), wk = 'tmdb:show:${(id - 1) ~/ _filesPerShow + 1}';
        final moved = (await repo.documents.byKey('$wk:s1:e51'))!;
        final incoming = await repo.versionsOf(moved.item.id);
        expect(incoming.map((f) => f.remoteId), unorderedEquals(['fid-${id - 1}', 'fid-$id']));
        expect(incoming.every((f) => f.matchLocked), isTrue);
        a.traffic.delay = b.traffic.delay = const Duration(milliseconds: 50);
        await change(7000000002);
        await a.measure(n, 'delta_A_50ms', expectedUploads: 1);
        await b.measure(n, 'delta_B_50ms', expectedUploads: 0);
        await checkSize(7000000002);
        await a.measure(n, 'idle_A_50ms', expectedUploads: 0);
        await b.measure(n, 'idle_B_50ms', expectedUploads: 0);
        if (n == 10000) await _verifyInterruptedRestore(tmp, url, user, n);
        await a.sync.close();
        await b.sync.close();
        a.api.close();
        b.api.close();
      },
      timeout: const Timeout(Duration(minutes: 60)),
      skip: (url == null || sizes == null) ? 'Run through TestFlutterAccountLibraryScale' : false,
    );
  }
}
