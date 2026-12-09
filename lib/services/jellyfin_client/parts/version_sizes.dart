part of '../../jellyfin_client.dart';

/// File-size labels for backends that keep them out of the item payload.
///
/// FnMOV never reports `MediaSources.Size`, so a movie with two copies (FnMOV
/// lists each physical folder as its own row, see [mergeDuplicateMovieCopies])
/// shows two versions whose picker rows say nothing about how large the files
/// are. Its web-player `/stream` API does report `file_stream.size`, which is
/// what [withVersionFileSizes] reads.
///
/// This is a label-only enrichment: every failure, timeout or unexpected
/// response leaves the versions exactly as they were, and the request never
/// blocks playback — it runs before a picker renders, not on the play path.
mixin _JellyfinVersionSizeMethods on _JellyfinClientInternals {
  /// In-flight or settled size lookups keyed by the item id that owns the
  /// file, so the detail screen and a picker opened right after it share one
  /// request instead of issuing two.
  final Map<String, Future<int?>> _fnMovFileSizeRequests = {};

  Future<List<MediaVersion>> withVersionFileSizes(MediaItem item, List<MediaVersion> versions) async {
    if (!_isFnMovServer || versions.length < 2) return versions;

    final sizes = await Future.wait([for (final version in versions) _fnMovFileSize(item, version)]);
    if (!sizes.any((size) => size != null)) return versions;

    final enriched = <MediaVersion>[];
    var changed = false;
    for (var i = 0; i < versions.length; i++) {
      final size = sizes[i];
      if (size == null || versions[i].parts.any((part) => (part.sizeBytes ?? 0) > 0)) {
        enriched.add(versions[i]);
        continue;
      }
      changed = true;
      enriched.add(_withSizeBytes(versions[i], size));
    }
    return changed ? enriched : versions;
  }

  Future<int?> _fnMovFileSize(MediaItem item, MediaVersion version) {
    final known = version.parts.fold<int>(0, (total, part) => total + (part.sizeBytes ?? 0));
    if (version.parts.isNotEmpty && version.parts.every((part) => (part.sizeBytes ?? 0) > 0)) {
      return Future.value(known);
    }
    final ownerId = _fnMovFileOwnerId(item, version);
    final cached = _fnMovFileSizeRequests[ownerId];
    if (cached != null) return cached;
    final request = FnMovPlaybackApi.resolveFileSize(
      baseUrl: connection.baseUrl,
      accessToken: connection.accessToken,
      itemId: ownerId,
      client: _http.inner,
    );
    _fnMovFileSizeRequests[ownerId] = request;
    return request;
  }

  /// Item id FnMOV's `/stream` endpoint expects for [version].
  ///
  /// A merged movie copy is keyed by its owning row's item id (see
  /// [MergedMovieCopies.versionFor]); every other version belongs to [item]
  /// itself, whose `MediaSource.Id` is not an item id on FnMOV.
  String _fnMovFileOwnerId(MediaItem item, MediaVersion version) {
    return mergedMovieRowForVersion(item.id, version.id)?.id ?? item.id;
  }

  MediaVersion _withSizeBytes(MediaVersion version, int sizeBytes) {
    final parts = version.parts.isEmpty
        ? [MediaPart(id: version.id, sizeBytes: sizeBytes)]
        : [
            for (final part in version.parts)
              MediaPart(
                id: part.id,
                streamPath: part.streamPath,
                file: part.file,
                sizeBytes: part.sizeBytes ?? sizeBytes,
                container: part.container,
                durationMs: part.durationMs,
                accessible: part.accessible,
                exists: part.exists,
                streams: part.streams,
              ),
          ];
    return MediaVersion(
      id: version.id,
      width: version.width,
      height: version.height,
      videoResolution: version.videoResolution,
      videoCodec: version.videoCodec,
      bitrate: version.bitrate,
      container: version.container,
      parts: parts,
      name: version.name,
      description: version.description,
    );
  }
}
