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
      name: base?.name,
      // The copies usually share resolution and codec, so `displayLabel`
      // cannot tell them apart. The file name is what actually differs.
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

class _MovieGroup {
  _MovieGroup({required MediaItem item, required this.identities}) : rows = [item];

  final List<MediaItem> rows;
  final Set<String> identities;
}
