part of 'library_repository.dart';

/// Public episode descriptions and artwork are fetched together as a season.
/// A page keeps the original local ids even when a season is subsequently
/// merged. Manual and sidecar metadata stays on its editable catalog row.
class _SeasonEpisodeDetails {
  _SeasonEpisodeDetails(this.db);
  final AppDatabase db;

  Future<Map<int, Map<String, dynamic>>> pages(Iterable<int> ids) async {
    final result = <int, Map<String, dynamic>>{};
    for (final chunk in ids.toSet().toList().slices(500)) {
      final rows = await db
          .customSelect(
            'SELECT id,payload FROM library_season_details WHERE id IN (${List.filled(chunk.length, '?').join(',')})',
            variables: [for (final id in chunk) Variable.withInt(id)],
          )
          .get();
      for (final row in rows) {
        final text = utf8.decode(zlib.decode(row.read<Uint8List>('payload')));
        result[row.read<int>('id')] = jsonDecode(text) as Map<String, dynamic>;
      }
    }
    return result;
  }

  Future<List<LibraryItemRow>> expand(Iterable<LibraryItemRow> items) async {
    final rows = items.toList();
    final data = await pages(rows.map((r) => r.seasonDetailsId).whereType<int>());
    return [for (final row in rows) _expand(row, data)];
  }

  LibraryItemRow _expand(LibraryItemRow row, Map<int, Map<String, dynamic>> data) {
    if (row.seasonDetailsId == null) return row;
    final fields = data[row.seasonDetailsId]?['${row.id}'] as List?;
    if (fields == null) throw StateError('Missing season metadata for episode ${row.id}');
    return row.copyWith(
      summary: Value(row.summary ?? fields[0] as String?),
      posterSource: Value(row.posterSource ?? fields[1] as String?),
      releaseDate: Value(row.releaseDate ?? fields[2] as String?),
      runtimeMs: Value(row.runtimeMs ?? fields[3] as int?),
      rating: Value(row.rating ?? (fields[4] as num?)?.toDouble()),
    );
  }

  Future<List<LibraryItemView>> views(Iterable<LibraryItemView> values) async {
    final list = values.toList();
    final items = await expand(list.map((v) => v.item));
    return [
      for (var i = 0; i < list.length; i++)
        if (identical(items[i], list[i].item))
          list[i]
        else
          LibraryItemView(
            item: items[i],
            state: list[i].state,
            episodeCount: list[i].episodeCount,
            watchedEpisodeCount: list[i].watchedEpisodeCount,
            continueRecencyMs: list[i].continueRecencyMs,
          ),
    ];
  }

  Future<void> put(int page, Map<String, dynamic> contents) async {
    final payload = Uint8List.fromList(zlib.encode(utf8.encode(jsonEncode(contents))));
    await db.customStatement(
      'INSERT INTO library_season_details(id,payload) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
      [page, payload],
    );
  }

  Future<LibraryItemsCompanion> detach(LibraryItemRow row, LibraryItemsCompanion changes) async {
    if (row.seasonDetailsId == null ||
        !(changes.summary.present ||
            changes.posterSource.present ||
            changes.releaseDate.present ||
            changes.runtimeMs.present ||
            changes.rating.present ||
            (changes.locked.present && changes.locked.value) ||
            changes.metadataSource.present)) {
      return changes;
    }
    final value = (await expand([row])).single.copyWithCompanion(changes);
    return changes.copyWith(
      seasonDetailsId: const Value(null),
      summary: Value(value.summary),
      posterSource: Value(value.posterSource),
      releaseDate: Value(value.releaseDate),
      runtimeMs: Value(value.runtimeMs),
      rating: Value(value.rating),
    );
  }
}
