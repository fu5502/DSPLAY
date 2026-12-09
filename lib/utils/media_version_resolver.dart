import '../media/media_item.dart';
import '../media/media_server_client.dart';
import '../media/media_version.dart';
import 'app_logger.dart';

List<MediaVersion>? _nonEmptyVersions(List<MediaVersion>? versions) {
  return versions == null || versions.isEmpty ? null : versions;
}

/// Resolve media versions for item-level actions without making every browse
/// row carry heavy backend-specific media-source payloads.
///
/// On backends whose item payload omits file sizes (FnMOV) the returned
/// versions are labelled with the server-reported size before a picker renders,
/// so every "Play Version"/download picker names how large each file is.
Future<List<MediaVersion>> resolveMediaVersions(
  MediaItem metadata,
  MediaServerClient client, {
  List<MediaVersion>? fallbackVersions,
}) async {
  final versions = await _resolveVersions(metadata, client, fallbackVersions);
  if (client is! VersionFileSizeClient || versions.length < 2) return versions;
  return (client as VersionFileSizeClient).withVersionFileSizes(metadata, versions);
}

Future<List<MediaVersion>> _resolveVersions(
  MediaItem metadata,
  MediaServerClient client,
  List<MediaVersion>? fallbackVersions,
) async {
  final inlineVersions = _nonEmptyVersions(metadata.mediaVersions);
  if (inlineVersions != null) return inlineVersions;

  final fallback = _nonEmptyVersions(fallbackVersions);
  if (fallback != null) return fallback;

  try {
    final fullMetadata = await client.fetchItem(metadata.id);
    return _nonEmptyVersions(fullMetadata?.mediaVersions) ?? const <MediaVersion>[];
  } catch (e, st) {
    appLogger.w(
      'Failed to resolve media versions for ${metadata.backend.id} item ${metadata.id}',
      error: e,
      stackTrace: st,
    );
    return const <MediaVersion>[];
  }
}
