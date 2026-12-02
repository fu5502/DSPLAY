import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/library/local_library_client.dart';
import 'package:ttplay/services/danmaku/danmaku_models.dart';
import 'package:ttplay/services/danmaku/danmaku_service.dart';
import 'package:ttplay/storage/mount_manager.dart';
import 'package:ttplay/storage/mount_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('episode match sends its series identity and honors a negative response with candidates', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    final mounts = MountManager(MountRegistry(db));
    final client = LocalLibraryClient(repository: repo, mounts: mounts);
    addTearDown(client.close);
    final showId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.show,
        libraryType: LibraryTypes.show,
        title: '宝珠',
        sortTitle: '宝珠',
        originalTitle: const Value('The Pearl'),
        aliases: const Value('寶珠\nPearl'),
        tmdbId: const Value('318349'),
        year: const Value(2026),
        addedAt: 1,
        updatedAt: 1,
      ),
    );
    final seasonId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.season,
        libraryType: LibraryTypes.show,
        title: '第二季',
        sortTitle: '2',
        parentId: Value(showId),
        showId: Value(showId),
        seasonNumber: const Value(2),
        year: const Value(2027),
        addedAt: 1,
        updatedAt: 1,
      ),
    );
    final episodeId = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.episode,
        libraryType: LibraryTypes.show,
        title: '启程',
        sortTitle: '3',
        originalTitle: const Value('Departure'),
        year: const Value(2028),
        showId: Value(showId),
        parentId: Value(seasonId),
        seasonNumber: const Value(2),
        episodeNumber: const Value(3),
        addedAt: 1,
        updatedAt: 1,
      ),
    );
    final episode = (await client.fetchItem('$episodeId'))!;
    final httpClient = MockClient((request) async {
      final body = jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>;
      expect(body['show_title'], '宝珠');
      expect(body['episode_title'], '启程');
      expect(body['season'], 2);
      expect(body['episode'], 3);
      expect(body['file_name'], 'video.mkv');
      expect(body.containsKey('year'), isFalse);
      expect(body.containsKey('original_title'), isFalse);
      final work = body['work'] as Map<String, dynamic>;
      expect(work['title'], '宝珠');
      expect(work['original_title'], 'The Pearl');
      expect(work['aliases'], ['寶珠', 'Pearl']);
      expect(work['year'], 2026);
      expect(work['season_year'], 2027);
      expect(work['tmdb_id'], '318349');
      return http.Response('{"matched":false,"matches":[{"episode_id":"999"}]}', 200);
    });
    addTearDown(httpClient.close);
    final service = DanmakuService(client: httpClient);
    final result = await service.match(
      const DanmakuServerConfig(serverUrl: 'https://example.test'),
      metadata: episode,
      activeFilePath: r'C:\Shows\video.mkv',
    );
    expect(result.matched, isFalse);
    expect(result.matches, isEmpty);
  });
}
