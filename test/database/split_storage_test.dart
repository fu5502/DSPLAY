import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/library/library_scanner.dart';
import 'package:ttplay/services/base_shared_preferences_service.dart';
import 'package:ttplay/storage/drivers/local_storage_driver.dart';
import 'package:ttplay/storage/storage_mount.dart';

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
        unorderedEquals(['store_pair', 'library_files', 'library_scan_states', 'scan_cache_stamp']),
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

  test('rebuilds missing caches and keeps a foreign cache intact', () async {
    await (await open(library)).close();
    final saved = await scan.rename('${directory.path}/saved.db');
    await (await open(library)).close();
    expect(await scan.exists(), isTrue);
    expect(await saved.exists(), isTrue);
    final mainSaved = await library.rename('${directory.path}/saved-main.db');
    await expectLater(open(library), throwsStateError);
    expect(await library.exists(), isFalse);
    await mainSaved.rename(library.path);
    final unrelated = File('${directory.path}/second/ttplay_library.db');
    await (await open(unrelated)).close();
    final secondScan = File('${unrelated.parent.path}/ttplay_scan.db');
    await secondScan.copy(scan.path);
    final before = await scan.readAsBytes();
    final reopened = await open(library);
    expect(await reopened.select(reopened.libraryFiles).get(), isEmpty);
    await reopened.close();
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

  test('a corrupt scan file is isolated and the replacement cache can reopen', () async {
    await (await open(library)).close();
    await scan.writeAsString('unreadable scan');
    final first = await open(library);
    await first.customStatement(
      "INSERT INTO mounts(id,kind,display_name,config_json,secrets,created_at) VALUES('q','quark','Disk','{}','{}',1)",
    );
    await LibraryRepository(first).upsertFile(mountId: 'q', path: '/later.mkv', role: 'video', scanId: 1);
    await first.close();
    final again = await open(library);
    addTearDown(again.close);
    expect((await again.select(again.libraryFiles).getSingle()).path, '/later.mkv');
    expect(await scan.readAsString(), 'unreadable scan');
  });

  test('Quark reclaims a manual binding by remote id even after a rename and path reuse', () async {
    final db = await open(library);
    await db.customStatement(
      "INSERT INTO mounts(id,kind,display_name,config_json,secrets,created_at) VALUES('q','quark','Disk','{}','{}',1)",
    );
    await db.customStatement(
      "INSERT INTO library_catalog_entries(id,kind,library_type,title,sort_title,added_at,updated_at) VALUES(8,'movie','movie','Right','right',1,1)",
    );
    final repo = LibraryRepository(db);
    final id = await repo.upsertFile(mountId: 'q', path: '/old.mkv', role: 'video', remoteId: 'original', scanId: 1);
    await repo.assignFile(id, 8, locked: true);
    await db.close();
    await scan.delete();
    final reopened = await open(library);
    addTearDown(reopened.close);
    final recovered = LibraryRepository(reopened);
    final other = await recovered.upsertFile(
      mountId: 'q',
      path: '/old.mkv',
      role: 'video',
      remoteId: 'replacement',
      scanId: 1,
    );
    expect((await recovered.getFile(other))!.matchLocked, isFalse);
    final same = await recovered.upsertFile(
      mountId: 'q',
      path: '/new.mkv',
      role: 'video',
      remoteId: 'original',
      scanId: 1,
    );
    expect(same, id);
    expect((await recovered.getFile(same))!.itemId, 8);
  });

  // Reproduce the v48 layout, including both reverse indexes living in scan.
  Future<void> finishV48(AppDatabase db) async {
    for (final table in ['member_media_links', 'member_media_observed']) {
      final ddl = (await db.customSelect("SELECT sql FROM main.sqlite_schema WHERE name='$table'").getSingle())
          .read<String>('sql');
      await db.customStatement(ddl.replaceFirst('CREATE TABLE ', 'CREATE TABLE scan.'));
      await db.customStatement('INSERT INTO scan.$table SELECT * FROM main.$table');
      await db.customStatement('DROP TABLE main.$table');
    }
    await db.customStatement('DROP TABLE main.library_source_bindings');
    await db.customStatement('DROP TABLE main.library_cache_state');
    await db.customStatement('DROP TABLE scan.scan_cache_stamp');
    await db.customStatement('PRAGMA main.user_version=48');
    await db.customStatement('PRAGMA scan.user_version=48');
    await db.close();
  }

  for (final withOldCache in [true, false]) {
    test('restores an offline v48 manual match and progress with old cache = $withOldCache', () async {
      final db = await open(library);
      final repo = LibraryRepository(db);
      const mount = StorageMount(id: 'disk', kind: StorageKind.local, displayName: 'Disk');
      await db.customStatement(
        "INSERT INTO mounts(id,kind,display_name,config_json,secrets,created_at) VALUES('disk','local','Disk','{}','{}',1)",
      );
      await db.customStatement(
        """INSERT INTO library_catalog_entries(id,kind,library_type,title,sort_title,tmdb_id,work_key,scraped_at,added_at,updated_at)
        VALUES(8,'movie','movie','Correct film','correct film','8','tmdb:movie:8',1,1,1)""",
      );
      final root = await directory.createTemp('movies-');
      await File('${root.path}/Wrong Name (2000).mkv').create();
      final driver = LocalStorageDriver(rootPath: root.path);
      await LibraryScanner(db, repo).scan(mount, driver);
      final id = (await db.select(db.libraryFiles).getSingle()).id;
      await repo.assignFile(id, 8, locked: true);
      await repo.setFavorite(8, favorite: true);
      await repo.setProgress(8, positionMs: 12345);
      expect(await db.select(db.libraryUserStates).get(), hasLength(1), reason: 'user state before upgrade');
      expect(
        await db.customSelect("SELECT pending FROM library_items WHERE media_id='tmdb:movie:8'").get(),
        hasLength(1),
        reason: 'pending before upgrade',
      );
      await finishV48(db);
      if (!withOldCache) await scan.delete();
      final upgraded = await open(library);
      expect(
        (await upgraded.customSelect('PRAGMA main.user_version').getSingle()).read<int>('user_version'),
        upgraded.schemaVersion,
      );
      final backups = await directory
          .list()
          .where((e) => e is Directory && e.path.contains('ttplay-backup-v48-'))
          .toList();
      expect(backups, hasLength(1));
      expect(await File('${backups.single.path}/ttplay_library.db').exists(), isTrue);
      expect(await File('${backups.single.path}/ttplay_scan.db').exists(), withOldCache);
      expect(await upgraded.select(upgraded.libraryFiles).get(), hasLength(withOldCache ? 1 : 0));
      await upgraded.close();
      await scan.delete();

      final fresh = await open(library);
      addTearDown(fresh.close);
      final restored = LibraryRepository(fresh);
      expect((await restored.getItem(8))!.item.title, 'Correct film');
      final states = await fresh.select(fresh.libraryUserStates).get();
      expect(states, hasLength(1), reason: 'user state after upgrade');
      final state = states.single;
      expect((state.favorite, state.positionMs), (true, 12345));
      expect(await fresh.select(fresh.libraryScanStates).get(), isEmpty);
      final other = await restored.upsertFile(mountId: 'disk', path: '/other.mkv', role: 'video', scanId: 1);
      expect(other, greaterThan(id));
      await restored.pruneEmptyTitles();
      await LibraryScanner(fresh, restored).scan(mount, driver);
      final matched = await restored.getFile(id);
      expect((matched!.path, matched.matchLocked, matched.itemId), ('/Wrong Name (2000).mkv', true, 8));
      final pending = await fresh.customSelect("SELECT pending FROM library_items WHERE media_id='tmdb:movie:8'").get();
      expect(pending, hasLength(1), reason: 'pending after scan');
      expect(pending.single.read<String>('pending'), contains('"$id"'));
    });
  }

  test('restoring an earlier main invalidates the same profile’s newer cache', () async {
    final first = await open(library);
    await first.customStatement(
      "INSERT INTO mounts(id,kind,display_name,config_json,secrets,created_at) VALUES('disk','local','Disk','{}','{}',1)",
    );
    await first.close();
    final backup = await library.copy('${directory.path}/earlier.db');
    final newer = await open(library);
    await LibraryRepository(newer).upsertFile(mountId: 'disk', path: '/later.mkv', role: 'video', scanId: 1);
    await newer.close();
    await backup.copy(library.path);
    final restored = await open(library);
    addTearDown(restored.close);
    expect(await restored.select(restored.libraryFiles).get(), isEmpty);
    expect(await restored.select(restored.mounts).get(), hasLength(1));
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
    } finally {
      await Future.wait([for (final db in dbs) db.close()]);
    }
  });
}
