import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/services/base_shared_preferences_service.dart';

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
    } finally {
      await Future.wait([for (final db in dbs) db.close()]);
    }
  });
}
