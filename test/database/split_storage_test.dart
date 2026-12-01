import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library/library_account_state.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/media/ids.dart';
import 'package:ttplay/models/sync_config_entry.dart';
import 'package:ttplay/services/base_shared_preferences_service.dart';
import 'package:ttplay/services/sync_config_store.dart';

import '../test_helpers/prefs.dart';

void main() {
  late Directory directory;
  late File library, scan;
  setUp(() async {
    resetSharedPreferencesForTest();
    directory = await Directory.systemTemp.createTemp('ttplay_split_test_');
    library = File('${directory.path}/ttplay_library.db');
    scan = File('${directory.path}/ttplay_scan.db');
  });
  tearDown(() => directory.delete(recursive: true));

  Future<AppDatabase> open(File path) async {
    final result = await AppDatabase.open(
      databaseFile: path,
      preferences: await BaseSharedPreferencesService.sharedCache(),
    );
    return result.database;
  }

  test('simultaneous native openers initialize the same store pair and reopen it', () async {
    final dbs = await Future.wait([open(library), open(library)]);
    try {
      for (final db in dbs) {
        expect(
          (await db.customSelect('PRAGMA database_list').get()).map((r) => r.read<String>('name')),
          contains('scan'),
        );
        expect((await db.customSelect('PRAGMA main.synchronous').getSingle()).read<int>('synchronous'), 2);
        expect((await db.customSelect('PRAGMA scan.synchronous').getSingle()).read<int>('synchronous'), 2);
      }
      await dbs.first.customStatement(
        "INSERT INTO mounts(id,kind,display_name,config_json,secrets,created_at) VALUES ('nas','webdav','NAS','{}','{}',1)",
      );
      await dbs.last.customStatement(
        "INSERT INTO library_files(mount_id,path,role,added_at) VALUES ('nas','/one.mkv','video',1)",
      );
      expect((await dbs.first.select(dbs.first.libraryFiles).get()).single.path, '/one.mkv');
    } finally {
      await Future.wait([for (final db in dbs) db.close()]);
    }
    final again = await open(library);
    try {
      expect((await again.select(again.libraryFiles).get()).single.path, '/one.mkv');
      final stamp = await again
          .customSelect('SELECT m.id AS a, s.id AS b FROM main.store_pair m, scan.store_pair s')
          .getSingle();
      expect(stamp.read<String>('a'), stamp.read<String>('b'));
      expect(
        (await again
                .customSelect("SELECT name FROM scan.sqlite_schema WHERE type='table' AND name NOT GLOB 'sqlite_*'")
                .get())
            .map((r) => r.read<String>('name')),
        unorderedEquals([
          'store_pair',
          'library_files',
          'library_scan_states',
          'member_media_links',
          'member_media_observed',
        ]),
      );
      final watched = StreamIterator(again.select(again.libraryFiles).watch());
      try {
        expect(await watched.moveNext(), isTrue);
        expect(watched.current, hasLength(1));
        await again.delete(again.mounts).go();
        expect(await watched.moveNext().timeout(const Duration(seconds: 3)), isTrue);
        expect(watched.current, isEmpty);
      } finally {
        await watched.cancel();
      }
    } finally {
      await again.close();
    }
  });

  test('rejects missing companions, orphan scan databases, and a scan from another profile', () async {
    await (await open(library)).close();
    final saved = await scan.rename('${directory.path}/saved.db');
    await expectLater(open(library), throwsA(predicate((e) => e.toString().contains('缺少扫描数据库'))));
    expect(await scan.exists(), isFalse);
    await saved.rename(scan.path);
    final mainSaved = await library.rename('${directory.path}/saved-main.db');
    await expectLater(open(library), throwsStateError);
    expect(await library.exists(), isFalse);
    await mainSaved.rename(library.path);
    final unrelated = File('${directory.path}/second/ttplay_library.db');
    await (await open(unrelated)).close();
    final secondScan = File('${unrelated.parent.path}/ttplay_scan.db');
    await secondScan.copy(scan.path);
    final before = await scan.readAsBytes();
    await expectLater(open(library), throwsA(predicate((e) => e.toString().contains('来自不同资料'))));
    expect(await scan.readAsBytes(), before);
  });

  test('an old single store is preserved for offline conversion', () async {
    final old = File('${directory.path}/ttplay_downloads.db');
    await old.writeAsBytes([1, 2, 3]);
    await expectLater(open(library), throwsStateError);
    expect(await library.exists(), isFalse);
    expect(await scan.exists(), isFalse);
    expect(await old.readAsBytes(), [1, 2, 3]);
  });

  test('in-memory devices and file-based device fixtures get private scans', () async {
    final dbs = [
      AppDatabase.forTesting(NativeDatabase.memory()),
      AppDatabase.forTesting(NativeDatabase.memory()),
      await open(File('${directory.path}/a.db')),
      await open(File('${directory.path}/b.db')),
    ];
    try {
      final ids = <String>{};
      for (final db in dbs) {
        ids.add((await db.customSelect('SELECT id FROM scan.store_pair').getSingle()).read<String>('id'));
      }
      expect(ids, hasLength(dbs.length));
      expect(await File('${directory.path}/a.scan.db').exists(), isTrue);
      expect(await File('${directory.path}/b.scan.db').exists(), isTrue);
      expect(await File('${directory.path}/a.user.db').exists(), isTrue);
      expect(await File('${directory.path}/b.user.db').exists(), isTrue);
    } finally {
      await Future.wait([for (final db in dbs) db.close()]);
    }
  });

  test('ttplay_user.db opens independently in WAL mode without ATTACH or store_pair', () async {
    final db = await open(library);
    try {
      final userFile = File('${directory.path}/ttplay_user.db');
      expect(await userFile.exists(), isTrue);

      final attached = (await db.customSelect('PRAGMA database_list').get())
          .map((r) => r.read<String>('name'))
          .toList();
      expect(attached, containsAll(['main', 'scan']));
      expect(attached, isNot(contains('user')));

      final userJournal = (await db.userDb.customSelect('PRAGMA journal_mode').getSingle()).read<String>(
        'journal_mode',
      );
      expect(userJournal.toLowerCase(), 'wal');

      final userTables =
          (await db.userDb
                  .customSelect("SELECT name FROM sqlite_master WHERE type='table' AND name NOT GLOB 'sqlite_*'")
                  .get())
              .map((r) => r.read<String>('name'))
              .toSet();
      expect(userTables, isNot(contains('store_pair')));
      expect(
        userTables,
        containsAll([
          'connections',
          'profiles',
          'profile_connections',
          'offline_watch_progress',
          'music_sessions',
          'sync_metadata',
          'user_watch_states',
          'user_lists',
          'user_list_entries',
          'user_kv_entries',
          'user_sync_outbox',
          'user_watch_revisions',
          'user_state_meta',
        ]),
      );

      final libraryTables =
          (await db
                  .customSelect("SELECT name FROM main.sqlite_schema WHERE type='table' AND name NOT GLOB 'sqlite_*'")
                  .get())
              .map((r) => r.read<String>('name'))
              .toSet();
      expect(libraryTables.where((name) => name.startsWith('scoped_')), isEmpty);
      expect(libraryTables, isNot(contains('work_watch_states')));
      expect(libraryTables, isNot(contains('sync_outbox')));
      expect(libraryTables, isNot(contains('sync_journal')));
      expect(libraryTables, contains('user_projection_state'));
    } finally {
      await db.close();
    }
  });

  test('wiping ttplay_library.db and ttplay_scan.db preserves all user data and re-projects on catalog return', () async {
    final speedSpec = SyncConfigSpec<double>(
      scope: SyncConfigScope.account,
      namespace: SyncConfigNamespaces.workSpeed,
      encode: (v) => {'speed': v},
      decode: (m) => (m['speed'] as num).toDouble(),
      isValid: (v) => v >= 0.25 && v <= 8.0,
    );

    final db = await open(library);
    final repo = LibraryRepository(db);
    final kv = SyncConfigStore(db);
    try {
      await db.setActiveScope('alice');
      final movieId = await repo.insertItem(
        LibraryItemsCompanion.insert(
          workKey: const Value('tmdb:movie:27205'),
          kind: LibraryKinds.movie,
          libraryType: LibraryTypes.movie,
          title: 'Inception',
          sortTitle: 'inception',
          tmdbId: const Value('27205'),
          scrapedAt: const Value(1000),
          addedAt: 1000,
          updatedAt: 1000,
        ),
      );
      await repo.setProgress(movieId, positionMs: 123456, durationMs: 8880000);
      await repo.setFavorite(movieId, favorite: true);
      final listId = await repo.createList(
        kind: LibraryListKinds.playlist,
        title: 'Sci-Fi Picks',
        summary: 'Top movies',
      );
      await repo.addToList(listId, movieId);
      await kv.write(speedSpec, 'tmdb:movie:27205', 1.5, workKey: 'tmdb:movie:27205');
      await db.userDb
          .into(db.userDb.profiles)
          .insert(
            ProfilesCompanion.insert(id: 'p1', kind: 'local', displayName: 'Alice', configJson: '{}', createdAt: 1),
          );
      await db.insertWatchAction(
        profileId: 'p1',
        serverId: ServerId('srv1'),
        ratingKey: 'rk1',
        actionType: OfflineActionType.watched.id,
      );
      await db.upsertMusicSession(
        const MusicSessionRow(
          profileId: 'p1',
          queueJson: '[{"id":"1"}]',
          orderJson: '[0]',
          cursor: 0,
          shuffled: false,
          repeatMode: 'off',
          positionMs: 4200,
          updatedAt: 1000,
        ),
      );
    } finally {
      kv.dispose();
      await db.close();
    }

    // Delete disposable library + scan databases completely while keeping ttplay_user.db.
    for (final path in [library.path, scan.path]) {
      for (final suffix in ['', '-journal', '-wal', '-shm']) {
        final f = File('$path$suffix');
        if (await f.exists()) await f.delete();
      }
    }
    expect(await File('${directory.path}/ttplay_user.db').exists(), isTrue);

    final rebuilt = await open(library);
    final rebuiltRepo = LibraryRepository(rebuilt);
    final rebuiltKv = SyncConfigStore(rebuilt);
    try {
      // Active scope and all durable user records survive intact.
      expect(await rebuilt.userDb.activeScope(), 'alice');
      final activeMirror = await rebuilt.customSelect('SELECT scope FROM member_sync_active').getSingleOrNull();
      expect(activeMirror?.read<String>('scope'), 'alice');
      expect(await rebuiltKv.read(speedSpec, 'tmdb:movie:27205'), 1.5);
      expect((await rebuilt.userDb.select(rebuilt.userDb.profiles).get()).single.displayName, 'Alice');
      expect(await rebuilt.getPendingWatchActions(profileId: 'p1'), hasLength(1));
      expect((await rebuilt.getMusicSession('p1'))?.positionMs, 4200);
      expect(await rebuilt.userDb.select(rebuilt.userDb.userSyncOutbox).get(), isNotEmpty);

      // Re-inserting the movie into the brand-new library catalog automatically re-projects watch state and user lists.
      final newMovieId = await rebuiltRepo.insertItem(
        LibraryItemsCompanion.insert(
          workKey: const Value('tmdb:movie:27205'),
          kind: LibraryKinds.movie,
          libraryType: LibraryTypes.movie,
          title: 'Inception',
          sortTitle: 'inception',
          tmdbId: const Value('27205'),
          scrapedAt: const Value(2000),
          addedAt: 2000,
          updatedAt: 2000,
        ),
      );
      final restored = (await rebuiltRepo.getItem(newMovieId))!;
      expect(restored.state, isNotNull);
      expect(restored.state!.positionMs, 123456);
      expect(restored.state!.favorite, isTrue);

      final lists = await rebuiltRepo.lists(LibraryListKinds.playlist);
      expect(lists, hasLength(1));
      expect(lists.single.title, 'Sci-Fi Picks');
      final listItems = await rebuiltRepo.listItems(lists.single.id);
      expect(listItems.map((e) => e.item.id), [newMovieId]);
    } finally {
      rebuiltKv.dispose();
      await rebuilt.close();
    }
  });

  test('switching scopes isolates watch states, user lists, and KV natively in ttplay_user.db', () async {
    final speedSpec = SyncConfigSpec<double>(
      scope: SyncConfigScope.account,
      namespace: SyncConfigNamespaces.workSpeed,
      encode: (v) => {'speed': v},
      decode: (m) => (m['speed'] as num).toDouble(),
      isValid: (v) => v >= 0.25 && v <= 8.0,
    );

    final db = await open(library);
    final repo = LibraryRepository(db);
    final kv = SyncConfigStore(db);
    final accountState = LibraryAccountState(db);
    try {
      final movieId = await repo.insertItem(
        LibraryItemsCompanion.insert(
          workKey: const Value('tmdb:movie:157336'),
          kind: LibraryKinds.movie,
          libraryType: LibraryTypes.movie,
          title: 'Interstellar',
          sortTitle: 'interstellar',
          tmdbId: const Value('157336'),
          scrapedAt: const Value(1000),
          addedAt: 1000,
          updatedAt: 1000,
        ),
      );

      // Seed guest data, then import into alice on first sign-in, then switch to isolated bob.
      await repo.setProgress(movieId, positionMs: 11000, durationMs: 100000);
      await kv.write(speedSpec, 'tmdb:movie:157336', 1.25);

      await db.userDb.importGuestToMember('alice');
      await accountState.restore('alice');
      expect((await repo.getItem(movieId))!.state!.positionMs, 11000);
      await repo.setProgress(movieId, positionMs: 22000, durationMs: 100000);
      final aliceList = await repo.createList(kind: LibraryListKinds.playlist, title: 'Alice Watchlist');
      await repo.addToList(aliceList, movieId);
      await kv.write(speedSpec, 'tmdb:movie:157336', 1.75);

      await accountState.save('alice');
      await accountState.restore('bob');
      expect((await repo.getItem(movieId))!.state, isNull);
      expect(await repo.lists(LibraryListKinds.playlist), isEmpty);
      expect(await kv.read(speedSpec, 'tmdb:movie:157336'), isNull);
      await repo.setProgress(movieId, positionMs: 33000, durationMs: 100000);
      await kv.write(speedSpec, 'tmdb:movie:157336', 2.0);

      // Switching back to alice restores alice's exact watch state, list, and KV.
      await accountState.save('bob');
      await accountState.restore('alice');
      expect((await repo.getItem(movieId))!.state!.positionMs, 22000);
      expect((await repo.lists(LibraryListKinds.playlist)).single.title, 'Alice Watchlist');
      expect(await kv.read(speedSpec, 'tmdb:movie:157336'), 1.75);
    } finally {
      kv.dispose();
      await db.close();
    }
  });
}
