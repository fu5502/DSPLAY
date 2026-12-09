import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/library/library_repository.dart';

void main() {
  late AppDatabase db;
  late LibraryRepository repo;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = LibraryRepository(db);
    await db
        .into(db.mounts)
        .insert(MountsCompanion.insert(id: 'm1', kind: 'local', displayName: 'Disk', configJson: '{}', createdAt: 0));
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addMovie(String title, {String? originalTitle, String? aliases}) async {
    final id = await repo.insertItem(
      LibraryItemsCompanion.insert(
        kind: LibraryKinds.movie,
        libraryType: LibraryTypes.movie,
        title: title,
        sortTitle: LibraryRepository.sortTitleFor(title),
        originalTitle: Value(originalTitle),
        aliases: Value(aliases),
        tmdbId: Value('${title.hashCode}'),
        scrapedAt: const Value(1),
        metadataSource: const Value('tmdb'),
        addedAt: 1000,
        updatedAt: 1000,
      ),
    );
    final fileId = await repo.upsertFile(
      mountId: 'm1',
      path: '/movies/$title.mkv',
      role: LibraryFileRoles.video,
      scanId: 1,
      size: 1024,
      modifiedAt: 1,
    );
    await repo.assignFile(fileId, id);
  }

  test('KT matches 开庭 first and excludes foreign intra-word alias noise', () async {
    await addMovie('一战再战', originalTitle: 'One Battle After Another', aliases: 'Sektor Test');
    await addMovie('名侦探柯南：百万美元的五棱星', originalTitle: 'Detective Conan', aliases: 'Detektiv Conan');
    await addMovie('指环王：力量之戒', originalTitle: 'The Rings of Power', aliases: 'Maktens ringar');
    await addMovie('挽救计划', originalTitle: 'Project Hail Mary', aliases: 'Projekt Hail Mary');
    await addMovie('开庭日', originalTitle: 'Trial Day');
    await addMovie('开庭', originalTitle: 'On the Docket');

    final ktHits = await repo.search('KT');
    expect(ktHits.map((e) => e.item.title).toList(), ['开庭', '开庭日']);

    final zhwHits = await repo.search('ZHW');
    expect(zhwHits.map((e) => e.item.title).toList(), ['指环王：力量之戒']);

    final kaitingHits = await repo.search('kaiting');
    expect(kaitingHits.map((e) => e.item.title).toList(), ['开庭', '开庭日']);

    final chineseHits = await repo.search('开庭');
    expect(chineseHits.map((e) => e.item.title).toList(), ['开庭', '开庭日']);
  });
}
