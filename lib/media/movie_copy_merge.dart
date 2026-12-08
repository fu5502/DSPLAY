import '../utils/external_ids.dart';
import 'media_item.dart';
import 'media_kind.dart';
import 'media_version.dart';

/// One movie as the library should present it: a canonical row plus every
/// duplicate row that folded into it.
///
/// [rows] starts with the canonical row and keeps the server's order for the
/// copies. Each row keeps its own `raw` DTO, so playback can resolve a version
/// id back to the row whose file the server will serve.
class MergedMovieCopies {
  const MergedMovieCopies({required this.rows});

  /// Canonical row first, then the copies in server order.
  final List<MediaItem> rows;

  MediaItem get canonical => rows.first;
  bool get hasCopies => rows.length > 1;

  /// The canonical row carrying one version per physical file.
  ///
  /// Version ids are the owning row's item id — see
  /// [MergedMovieCopies.versionFor] for why.
  MediaItem get item {
    final versions = [for (final row in rows) ?_versionForRow(row)];
    return canonical.copyWith(mediaVersions: versions.isEmpty ? null : List.unmodifiable(versions));
  }

  /// The version [row] contributes, keyed by the row's own item id.
  ///
  /// Some servers (FnMOV) give every copy of a movie the *same*
  /// `MediaSource.Id` while each row resolves its own file, so a version list
  /// keyed by source id cannot tell the copies apart and collapses them into
  /// one. The row's item id is unique per physical file and is what the
  /// streaming endpoint actually resolves, so it is the version identity here.
  ///
  /// A row carrying several `MediaSources` of its own contributes its first
  /// one: the id has to stay unique per row for [versionFor] to resolve it,
  /// and the row's own remaining sources stay reachable through its own
  /// detail fetch.
  static MediaVersion? _versionForRow(MediaItem row) {
    if (row.id.isEmpty) return null;
    final existing = row.mediaVersions;
    final base = existing == null || existing.isEmpty ? null : existing.first;
    return MediaVersion(
      id: row.id,
      width: base?.width,
      height: base?.height,
      videoResolution: base?.videoResolution,
      videoCodec: base?.videoCodec,
      bitrate: base?.bitrate,
      container: base?.container,
      parts: base?.parts ?? const [],
      // The copies usually share resolution, codec and container, so the
      // technical label alone cannot tell them apart — the file name is what
      // actually differs. [MediaVersion.displayLabel] prefixes it to that
      // label, and it is not part of `signature`, so saved version
      // preferences keep matching.
      name: base?.name ?? _fileName(row),
      description: base?.description ?? _fileName(row),
    );
  }

  /// The row that owns [versionId], or null when no merged row claims it.
  MediaItem? versionFor(String versionId) {
    for (final row in rows) {
      if (row.id == versionId) return row;
    }
    return null;
  }

  static String? _fileName(MediaItem row) {
    final path = row.raw?['Path'];
    if (path is! String || path.isEmpty) return null;
    final separator = path.lastIndexOf(RegExp(r'[/\\]'));
    final name = separator >= 0 ? path.substring(separator + 1) : path;
    return name.isEmpty ? null : name;
  }
}

/// Group movie rows that describe the same movie, in server order.
///
/// Rows are the same movie when they share a strong external id (TMDB / IMDb /
/// TVDB); title and year alone can collide across unrelated films, so rows
/// without any strong id are never grouped. Non-movie rows pass through
/// untouched. A row may bridge two earlier groups (one row carries TMDB,
/// another only IMDb) — those fold into the earliest group so one movie always
/// has one canonical row.
List<MergedMovieCopies> groupDuplicateMovieCopies(Iterable<MediaItem> items) {
  final groups = <_MovieGroup>[];
  for (final item in items) {
    if (item.kind != MediaKind.movie) continue;
    final identities = _movieIdentityKeys(item);
    if (identities.isEmpty) continue;

    final matches = [
      for (final group in groups)
        if (group.identities.any(identities.contains)) group,
    ];
    if (matches.isEmpty) {
      groups.add(_MovieGroup(item: item, identities: {...identities}));
      continue;
    }
    final target = matches.first;
    target.rows.add(item);
    target.identities.addAll(identities);
    for (final absorbed in matches.skip(1)) {
      target.rows.addAll(absorbed.rows.skip(1));
      target.identities.addAll(absorbed.identities);
      groups.remove(absorbed);
    }
  }
  return [for (final group in groups) MergedMovieCopies(rows: List.unmodifiable(group.rows))];
}

/// Collapse library rows that describe the same movie into one item with every
/// playable version attached.
///
/// Some MediaBrowser servers (FnMOV is the motivating case) return one row per
/// physical folder for the same movie instead of exposing those files as
/// `MediaSources` on one row. The first row of each group is the canonical
/// display row, preserving the server's sort order; metadata always comes from
/// it. Non-movie rows and ungrouped rows are returned unchanged.
List<MediaItem> mergeDuplicateMovieCopies(Iterable<MediaItem> items) {
  final groups = groupDuplicateMovieCopies(items);
  // Every grouped row, not just the canonical ones: a copy must be recognised
  // so it can be dropped, and a group whose canonical row is absent from this
  // slice still has to surface once.
  final groupOfRowId = {
    for (final group in groups)
      for (final row in group.rows) row.id: group,
  };

  final result = <MediaItem>[];
  final emitted = <String>{};
  for (final item in items) {
    final group = groupOfRowId[item.id];
    if (group == null || !group.hasCopies) {
      result.add(item);
      continue;
    }
    // One card per group, at the position of its first row in server order.
    if (emitted.add(group.canonical.id)) result.add(group.item);
  }
  return List.unmodifiable(result);
}

/// Whether [items] contain at least one group of movie rows sharing a strong
/// external identity. Lets callers avoid the cost of a completeness pass on
/// ordinary libraries.
bool hasDuplicateMovieCopies(Iterable<MediaItem> items) => groupDuplicateMovieCopies(items).any((g) => g.hasCopies);

/// Group raw server rows (`BaseItemDto` maps) that describe the same movie.
///
/// The raw-row twin of [groupDuplicateMovieCopies], for surfaces that hand the
/// server's DTOs straight to a mapper instead of going through [MediaItem] —
/// the "Recently Added" hub row and its see-all page. Same identity rule: a
/// strong external id, never title or year.
List<List<Map<String, dynamic>>> groupDuplicateMovieRows(Iterable<Map<String, dynamic>> rows) {
  final groups = <_RawMovieGroup>[];
  for (final row in rows) {
    if (!_isMovieRow(row)) continue;
    final identities = _rowIdentityKeys(row);
    if (identities.isEmpty) continue;

    final matches = [
      for (final group in groups)
        if (group.identities.any(identities.contains)) group,
    ];
    if (matches.isEmpty) {
      groups.add(_RawMovieGroup(rows: [row], identities: {...identities}));
      continue;
    }
    final target = matches.first;
    target.rows.add(row);
    target.identities.addAll(identities);
    for (final absorbed in matches.skip(1)) {
      target.rows.addAll(absorbed.rows.skip(1));
      target.identities.addAll(absorbed.identities);
      groups.remove(absorbed);
    }
  }
  return [for (final group in groups) List<Map<String, dynamic>>.unmodifiable(group.rows)];
}

/// Raw rows in [rows] with every duplicate movie copy removed, canonical row
/// first. Rows that are not part of a duplicate group are returned untouched, in
/// place.
List<Map<String, dynamic>> dedupeMovieRows(Iterable<Map<String, dynamic>> rows) {
  final groups = groupDuplicateMovieRows(rows).where((group) => group.length > 1).toList();
  if (groups.isEmpty) return List<Map<String, dynamic>>.unmodifiable(rows);

  final groupOfRowId = <String, List<Map<String, dynamic>>>{};
  for (final group in groups) {
    for (final row in group) {
      final id = row['Id'];
      if (id is String) groupOfRowId[id] = group;
    }
  }

  final result = <Map<String, dynamic>>[];
  final emitted = <List<Map<String, dynamic>>>{};
  for (final row in rows) {
    final id = row['Id'];
    final group = id is String ? groupOfRowId[id] : null;
    if (group == null) {
      result.add(row);
      continue;
    }
    // One entry per group, at the position of its first row.
    if (emitted.add(group)) result.add(group.first);
  }
  return List<Map<String, dynamic>>.unmodifiable(result);
}

bool _isMovieRow(Map<String, dynamic> row) => (row['Type'] as String?)?.toLowerCase() == 'movie';

Set<String> _rowIdentityKeys(Map<String, dynamic> row) {
  final providerIds = row['ProviderIds'];
  if (providerIds is! Map) return const {};
  final ids = ExternalIds.fromJellyfinProviderIds(providerIds.map((key, value) => MapEntry(key.toString(), value)));
  return {
    if (ids.imdb != null) 'imdb:${ids.imdb}',
    if (ids.tmdb != null) 'tmdb:${ids.tmdb}',
    if (ids.tvdb != null) 'tvdb:${ids.tvdb}',
  };
}

Set<String> _movieIdentityKeys(MediaItem item) {
  final providerIds = item.raw?['ProviderIds'];
  if (providerIds is! Map) return const {};
  final ids = ExternalIds.fromJellyfinProviderIds(providerIds.map((key, value) => MapEntry(key.toString(), value)));
  return {
    if (ids.imdb != null) 'imdb:${ids.imdb}',
    if (ids.tmdb != null) 'tmdb:${ids.tmdb}',
    if (ids.tvdb != null) 'tvdb:${ids.tvdb}',
  };
}

class _RawMovieGroup {
  _RawMovieGroup({required this.rows, required this.identities});

  final List<Map<String, dynamic>> rows;
  final Set<String> identities;
}

class _MovieGroup {
  _MovieGroup({required MediaItem item, required this.identities}) : rows = [item];

  final List<MediaItem> rows;
  final Set<String> identities;
}
