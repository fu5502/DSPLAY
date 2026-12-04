import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../database/app_database.dart';
import '../media/media_source_info.dart';
import '../mpv/mpv.dart';
import '../utils/app_logger.dart';
import '../utils/subtitle_matching_utils.dart';
import 'online_subtitle_store.dart';
import 'playback_initialization_types.dart';
import 'playback_subtitle_resolver.dart';
import 'subtitle_preference.dart';

enum SavedSubtitleKind { off, online, externalUri, sourceStream, embedded }

class SavedSubtitleChoice {
  const SavedSubtitleChoice({
    required this.kind,
    this.onlineRowId,
    this.onlineSha256,
    this.uri,
    this.sourceStreamId,
    this.embeddedOrdinal,
    this.language,
    this.title,
    this.codec,
    this.forced = false,
  });

  const SavedSubtitleChoice.off() : this(kind: SavedSubtitleKind.off);

  const SavedSubtitleChoice.online({
    int? onlineRowId,
    String? onlineSha256,
    String? uri,
    String? language,
    String? title,
    String? codec,
    bool forced = false,
  }) : this(
         kind: SavedSubtitleKind.online,
         onlineRowId: onlineRowId,
         onlineSha256: onlineSha256,
         uri: uri,
         language: language,
         title: title,
         codec: codec,
         forced: forced,
       );

  const SavedSubtitleChoice.externalUri({
    required String uri,
    String? language,
    String? title,
    String? codec,
    bool forced = false,
  }) : this(
         kind: SavedSubtitleKind.externalUri,
         uri: uri,
         language: language,
         title: title,
         codec: codec,
         forced: forced,
       );

  const SavedSubtitleChoice.sourceStream({
    required int sourceStreamId,
    int? embeddedOrdinal,
    String? language,
    String? title,
    String? codec,
    bool forced = false,
  }) : this(
         kind: SavedSubtitleKind.sourceStream,
         sourceStreamId: sourceStreamId,
         embeddedOrdinal: embeddedOrdinal,
         language: language,
         title: title,
         codec: codec,
         forced: forced,
       );

  const SavedSubtitleChoice.embedded({
    int? embeddedOrdinal,
    String? language,
    String? title,
    String? codec,
    bool forced = false,
  }) : this(
         kind: SavedSubtitleKind.embedded,
         embeddedOrdinal: embeddedOrdinal,
         language: language,
         title: title,
         codec: codec,
         forced: forced,
       );

  final SavedSubtitleKind kind;
  final int? onlineRowId;
  final String? onlineSha256;
  final String? uri;
  final int? sourceStreamId;
  final int? embeddedOrdinal;
  final String? language;
  final String? title;
  final String? codec;
  final bool forced;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    if (onlineRowId != null) 'onlineRowId': onlineRowId,
    if (onlineSha256 != null && onlineSha256!.isNotEmpty) 'onlineSha256': onlineSha256,
    if (uri != null && uri!.isNotEmpty) 'uri': uri,
    if (sourceStreamId != null) 'sourceStreamId': sourceStreamId,
    if (embeddedOrdinal != null) 'embeddedOrdinal': embeddedOrdinal,
    if (language != null && language!.isNotEmpty) 'language': language,
    if (title != null && title!.isNotEmpty) 'title': title,
    if (codec != null && codec!.isNotEmpty) 'codec': codec,
    if (forced) 'forced': true,
  };

  static SavedSubtitleChoice? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final kindName = raw['kind'];
    if (kindName is! String) return null;
    final kind = SavedSubtitleKind.values.where((k) => k.name == kindName).firstOrNull;
    if (kind == null) return null;
    return SavedSubtitleChoice(
      kind: kind,
      onlineRowId: (raw['onlineRowId'] as num?)?.toInt(),
      onlineSha256: _nonEmptyString(raw['onlineSha256']),
      uri: _nonEmptyString(raw['uri']),
      sourceStreamId: (raw['sourceStreamId'] as num?)?.toInt(),
      embeddedOrdinal: (raw['embeddedOrdinal'] as num?)?.toInt(),
      language: _nonEmptyString(raw['language']),
      title: _nonEmptyString(raw['title']),
      codec: _nonEmptyString(raw['codec']),
      forced: raw['forced'] == true,
    );
  }

  /// Resolves this saved per-item choice into a [SubtitlePreference] for one open.
  ///
  /// Returns `null` when the target no longer exists (e.g. deleted online
  /// subtitle cache or removed external file) so fallback tiers run cleanly.
  SubtitlePreference? toSubtitlePreference({
    required List<CachedOnlineSubtitle> cachedOnline,
    required bool forExoPlayer,
    required List<PlaybackSubtitleSidecar> sidecars,
    required MediaSourceInfo? mediaInfo,
  }) {
    switch (kind) {
      case SavedSubtitleKind.off:
        return const SubtitlePreference.off();

      case SavedSubtitleKind.online:
        CachedOnlineSubtitle? matched;
        if (onlineRowId != null) {
          for (final item in cachedOnline) {
            if (item.id == onlineRowId) {
              matched = item;
              break;
            }
          }
        }
        if (matched == null && onlineSha256 != null && onlineSha256!.isNotEmpty) {
          final targetSha = onlineSha256!.toLowerCase();
          for (final item in cachedOnline) {
            if (item.sha256.toLowerCase() == targetSha) {
              matched = item;
              break;
            }
          }
        }
        if (matched == null && uri != null && uri!.isNotEmpty) {
          final targetKey = normalizeSubtitleUriKey(uri!);
          for (final item in cachedOnline) {
            if (normalizeSubtitleUriKey(item.absPath) == targetKey) {
              matched = item;
              break;
            }
          }
        }
        if (matched == null) return null;
        return SubtitlePreference.track(
          SubtitleTrack.uri(
            matched.playableUri(forExoPlayer: forExoPlayer),
            title: matched.title,
            language: matched.language,
            codec: matched.format,
          ),
        );

      case SavedSubtitleKind.externalUri:
        if (uri == null || uri!.isEmpty) return null;
        final targetKey = normalizeSubtitleUriKey(uri!);
        for (final sidecar in sidecars) {
          final sidecarUri = sidecar.track.uri;
          if (sidecarUri != null && sidecarUri.isNotEmpty && normalizeSubtitleUriKey(sidecarUri) == targetKey) {
            return SubtitlePreference.track(sidecar.track);
          }
        }
        // Loopback proxy URLs (local-library WebDAV/SMB/Quark mounts) change
        // port/token across app restarts while keeping the same filename and
        // metadata; match by filename + metadata when exact URI misses.
        final targetName = _uriBasename(uri!);
        if (targetName != null && targetName.isNotEmpty) {
          SubtitleTrack? best;
          var bestScore = -1;
          for (final sidecar in sidecars) {
            final sidecarUri = sidecar.track.uri;
            if (sidecarUri == null || sidecarUri.isEmpty) continue;
            if (_uriBasename(sidecarUri) != targetName) continue;
            if (sidecar.track.isContainer) continue;
            var score = 1;
            if (title != null && sidecar.track.title == title) score += 4;
            if (language != null && sidecar.track.language == language) score += 2;
            if (codec != null && sidecar.track.codec == codec) score += 1;
            if (score > bestScore) {
              bestScore = score;
              best = sidecar.track;
            }
          }
          if (best != null) return SubtitlePreference.track(best);
        }
        return null;

      case SavedSubtitleKind.sourceStream:
        final streamId = sourceStreamId;
        if (streamId != null && mediaInfo != null) {
          for (final row in mediaInfo.subtitleTracks) {
            if (row.id == streamId) {
              PlaybackSubtitleSidecar? matchingSidecar;
              for (final sidecar in sidecars) {
                if (sidecar.sourceStreamId == row.id) {
                  matchingSidecar = sidecar;
                  break;
                }
              }
              return SubtitlePreference.track(
                PlaybackSubtitleResolver.subtitleTrackForSource(row, sidecar: matchingSidecar),
              );
            }
          }
        }
        return SubtitlePreference.exact(
          SubtitleExactMatch(ordinal: embeddedOrdinal, language: language, title: title, codec: codec, forced: forced),
        );

      case SavedSubtitleKind.embedded:
        return SubtitlePreference.exact(
          SubtitleExactMatch(ordinal: embeddedOrdinal, language: language, title: title, codec: codec, forced: forced),
        );
    }
  }

  static String? _uriBasename(String raw) {
    final parsed = Uri.tryParse(raw.trim());
    if (parsed != null && parsed.pathSegments.isNotEmpty) {
      final last = parsed.pathSegments.last.trim().toLowerCase();
      if (last.isNotEmpty) return last;
    }
    final base = p.basename(raw.trim()).toLowerCase();
    return base.isEmpty ? null : base;
  }

  static String? _nonEmptyString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class ItemTrackPref {
  const ItemTrackPref({this.primarySubtitle, this.secondarySubtitle, required this.updatedAt});

  final SavedSubtitleChoice? primarySubtitle;
  final SavedSubtitleChoice? secondarySubtitle;
  final int updatedAt;

  Map<String, dynamic> toJson() => {
    if (primarySubtitle != null) 'primarySubtitle': primarySubtitle!.toJson(),
    if (secondarySubtitle != null) 'secondarySubtitle': secondarySubtitle!.toJson(),
    'updatedAt': updatedAt,
  };

  static ItemTrackPref? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final primary = SavedSubtitleChoice.fromJson(raw['primarySubtitle']);
    final secondary = SavedSubtitleChoice.fromJson(raw['secondarySubtitle']);
    if (primary == null && secondary == null) return null;
    final updatedAt = (raw['updatedAt'] as num?)?.toInt() ?? 0;
    return ItemTrackPref(primarySubtitle: primary, secondarySubtitle: secondary, updatedAt: updatedAt);
  }
}

/// Persists exact per-item/per-source primary and secondary subtitle choices in
/// `library_settings` (no database schema change) as a universal fallback across
/// all backends (`local-library`, Plex, Jellyfin, Emby, offline).
class ItemTrackPrefsStore {
  ItemTrackPrefsStore(this._db, {this.maxEntries = defaultMaxEntries});

  static const String _keyPrefix = 'item-track-pref:';
  static const int defaultMaxEntries = 2000;

  final AppDatabase _db;
  final int maxEntries;

  static String? _normalizeSourceId(String? mediaSourceId) {
    final trimmed = mediaSourceId?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static String _baseKey(String itemGlobalKey) => '$_keyPrefix$itemGlobalKey';

  static String _scopedKey(String itemGlobalKey, String mediaSourceId) => '$_keyPrefix$itemGlobalKey::$mediaSourceId';

  Future<ItemTrackPref?> _readKey(String key) async {
    final row = await (_db.select(_db.librarySettings)..where((t) => t.key.equals(key))).getSingleOrNull();
    if (row == null) return null;
    try {
      final decoded = jsonDecode(row.value);
      return ItemTrackPref.fromJson(decoded);
    } catch (e) {
      appLogger.d('Failed decoding item track pref for $key', error: e);
      return null;
    }
  }

  Future<ItemTrackPref?> readForItem(String itemGlobalKey, {String? mediaSourceId}) async {
    final normalizedSource = _normalizeSourceId(mediaSourceId);
    if (normalizedSource != null) {
      final scoped = await _readKey(_scopedKey(itemGlobalKey, normalizedSource));
      if (scoped != null) return scoped;
    }
    return _readKey(_baseKey(itemGlobalKey));
  }

  Future<void> savePrimarySubtitle(String itemGlobalKey, SavedSubtitleChoice choice, {String? mediaSourceId}) async {
    final existing = await readForItem(itemGlobalKey, mediaSourceId: mediaSourceId);
    final updated = ItemTrackPref(
      primarySubtitle: choice,
      secondarySubtitle: choice.kind == SavedSubtitleKind.off ? null : existing?.secondarySubtitle,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _writePref(itemGlobalKey, updated, mediaSourceId: mediaSourceId);
  }

  Future<void> saveSecondarySubtitle(String itemGlobalKey, SavedSubtitleChoice? choice, {String? mediaSourceId}) async {
    final existing = await readForItem(itemGlobalKey, mediaSourceId: mediaSourceId);
    final nextSecondary = (choice == null || choice.kind == SavedSubtitleKind.off) ? null : choice;
    if (nextSecondary == null && existing?.primarySubtitle == null) {
      await _deleteKeys(itemGlobalKey, mediaSourceId: mediaSourceId);
      return;
    }
    final updated = ItemTrackPref(
      primarySubtitle: existing?.primarySubtitle,
      secondarySubtitle: nextSecondary,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _writePref(itemGlobalKey, updated, mediaSourceId: mediaSourceId);
  }

  Future<void> _deleteKeys(String itemGlobalKey, {String? mediaSourceId}) async {
    final normalizedSource = _normalizeSourceId(mediaSourceId);
    final keys = <String>[
      _baseKey(itemGlobalKey),
      if (normalizedSource != null) _scopedKey(itemGlobalKey, normalizedSource),
    ];
    await (_db.delete(_db.librarySettings)..where((t) => t.key.isIn(keys))).go();
  }

  Future<void> _writePref(String itemGlobalKey, ItemTrackPref pref, {String? mediaSourceId}) async {
    final normalizedSource = _normalizeSourceId(mediaSourceId);
    final keysToWrite = <String>[
      _baseKey(itemGlobalKey),
      if (normalizedSource != null) _scopedKey(itemGlobalKey, normalizedSource),
    ];
    final encoded = jsonEncode(pref.toJson());
    var insertedNewKey = false;
    await _db.transaction(() async {
      for (final key in keysToWrite) {
        final existing = await (_db.select(_db.librarySettings)..where((t) => t.key.equals(key))).getSingleOrNull();
        if (existing == null) insertedNewKey = true;
        await _db
            .into(_db.librarySettings)
            .insertOnConflictUpdate(LibrarySettingsCompanion.insert(key: key, value: encoded));
      }
      if (insertedNewKey) {
        await _pruneIfNeeded();
      }
    });
  }

  Future<void> _pruneIfNeeded() async {
    final rows = await (_db.select(_db.librarySettings)..where((t) => t.key.like('$_keyPrefix%'))).get();
    if (rows.length <= maxEntries) return;
    final withTime = <({String key, int updatedAt})>[];
    for (final row in rows) {
      var updatedAt = 0;
      try {
        final decoded = jsonDecode(row.value);
        if (decoded is Map<String, dynamic>) {
          updatedAt = (decoded['updatedAt'] as num?)?.toInt() ?? 0;
        }
      } catch (_) {}
      withTime.add((key: row.key, updatedAt: updatedAt));
    }
    withTime.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    final excess = withTime.length - maxEntries;
    if (excess <= 0) return;
    final keysToDelete = withTime.take(excess).map((e) => e.key).toList(growable: false);
    await (_db.delete(_db.librarySettings)..where((t) => t.key.isIn(keysToDelete))).go();
  }
}
