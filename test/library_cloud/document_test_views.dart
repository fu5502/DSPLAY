import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/library/library_repository.dart';

/// Enumerate documents through the same detail/source readers as the local media client.
Future<List<LibraryFileRow>> documentFiles(AppDatabase db) async {
  final repo = LibraryRepository(db);
  final roots = await repo.queryTitles(const LibraryQuery(libraryType: '', limit: 10000));
  final files = <LibraryFileRow>[];
  for (final root in roots.items) {
    final leaves = root.item.kind == 'show' ? await repo.episodesOfShow(root.item.id) : [root];
    for (final leaf in leaves) {
      files.addAll(await repo.versionsOf(leaf.item.id));
    }
  }
  return files;
}
