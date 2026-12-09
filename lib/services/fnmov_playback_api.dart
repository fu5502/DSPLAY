import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../utils/media_server_timeouts.dart';

/// Resolves playback for FnMOV (飞牛影视) `.strm` library items.
///
/// FnMOV does not implement Jellyfin's `/Items/{id}/PlaybackInfo`; for a
/// `.strm` item its `/Videos/{id}/stream` route answers 400 as well. The
/// library is still playable through FnMOV's own web-player API, which
/// returns the resolved direct URL for the item. This is a deliberately
/// narrow compatibility shim: callers only use it for `.strm` sources, and a
/// failure falls back to the normal Jellyfin stream URL.
class FnMovPlaybackApi {
  FnMovPlaybackApi._();

  /// Constants from FnMOV's web client request signature. They are protocol
  /// identifiers published in the server's own web bundle, not user
  /// credentials; the user token still travels in the Authorization header.
  static const _signatureSecret = 'NDzZTVxnRKP8Z0jXg1VAMonaG8akvh';
  static const _signatureApiKey = '16CCEB3D-AB42-077D-36A1-F355324E4237';
  static const _clientVersion = '640';
  static const _endpoint = '/v/api/v1/stream';
  static const _playEndpoint = '/v/api/v1/play/play';

  /// The web client's "no subtitle" sentinel. FnMOV rejects an empty
  /// `subtitle_guid` outright and burns whatever guid it is given.
  static const _noSubtitle = '_no_display_';

  static final _random = Random.secure();

  /// Returns the first direct-play URL FnMOV exposes for [itemId], or null
  /// when this is not an FnMOV server (or the item has no direct link).
  static Future<String?> resolveDirectUrl({
    required String baseUrl,
    required String accessToken,
    required String itemId,
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final data = await _postSigned(httpClient, baseUrl, accessToken, _endpoint, {
        'media_guid': itemId,
        'ip': Uuid().v4(),
        'header': {
          'User-Agent': ['DSPLAY'],
        },
      });
      final qualities = data?['direct_link_qualities'];
      if (qualities is! List) return null;
      for (final entry in qualities) {
        if (entry is! Map) continue;
        final url = entry['url'];
        if (url is String && url.trim().isNotEmpty) return url.trim();
      }
      return null;
    } catch (_) {
      // FnMOV is an optional compatibility path. Any transport, signature or
      // response-shape failure must leave normal Jellyfin playback intact.
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  /// Returns the on-disk byte size FnMOV reports for [itemId], or null when
  /// the server did not answer with one.
  ///
  /// FnMOV omits `MediaSources.Size` from every Jellyfin-shaped item payload,
  /// but the same `/stream` call the web player makes carries
  /// `file_stream.size`. Used to label versions in pickers; callers must
  /// tolerate null and must not block UI on it.
  static Future<int?> resolveFileSize({
    required String baseUrl,
    required String accessToken,
    required String itemId,
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final data = await _postSigned(httpClient, baseUrl, accessToken, _endpoint, {
        'media_guid': itemId,
        'ip': Uuid().v4(),
        'header': {
          'User-Agent': ['DSPLAY'],
        },
      });
      final file = data?['file_stream'];
      final size = file is Map ? file['size'] : null;
      return size is num && size > 0 ? size.toInt() : null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  /// Asks FnMOV's web player for an HLS playlist of [itemId] and returns its
  /// URL, or null when FnMOV cannot serve one.
  ///
  /// Disc images (ISO) are the motivating case: `/Videos/{id}/stream` hands
  /// the raw UDF image to the player, and a demuxer that does not know the
  /// container reports `mpeg: read_timestamp() failed in the middle`. FnMOV's
  /// own player never fetches the image — it asks `/play/play` for a playlist
  /// the server transcodes, which is what this reproduces.
  ///
  /// [maxBitrateBps] caps the rendition picked (a quality preset); null keeps
  /// the largest one the server offers, i.e. the source's own resolution.
  /// [audioListIndex] selects an entry of the item's `audio_streams` (0-based
  /// among audio tracks only).
  static Future<String?> resolveDiscImageHlsUrl({
    required String baseUrl,
    required String accessToken,
    required String itemId,
    int? maxBitrateBps,
    int audioListIndex = 0,
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final stream = await _postSigned(httpClient, baseUrl, accessToken, _endpoint, {
        'media_guid': itemId,
        'ip': Uuid().v4(),
        'header': {
          'User-Agent': ['DSPLAY'],
        },
      });
      if (stream == null) return null;
      final video = stream['video_stream'];
      final videoGuid = video is Map ? video['guid'] : null;
      final videoCodec = video is Map ? video['codec_name'] : null;
      final qualities = [
        for (final entry in (stream['qualities'] as List? ?? const []))
          if (entry is Map && entry['bitrate'] is num) entry,
      ]..sort((a, b) => (b['bitrate'] as num).compareTo(a['bitrate'] as num));
      final audios = [
        for (final entry in (stream['audio_streams'] as List? ?? const []))
          if (entry is Map) entry,
      ];
      final audio = audioListIndex >= 0 && audioListIndex < audios.length
          ? audios[audioListIndex]
          : (audios.isEmpty ? null : audios.first);
      final channels = _channelsFor(audio);

      // The largest rendition that still fits the cap; when every one is
      // above it, the smallest is the closest the server can get.
      Map? quality;
      for (final entry in qualities) {
        if (maxBitrateBps == null || (entry['bitrate'] as num) <= maxBitrateBps) {
          quality = entry;
          break;
        }
      }
      quality ??= qualities.isEmpty ? null : qualities.last;

      // Matching the source codec lets FnMOV remux instead of re-encoding;
      // h264 is the compatibility floor when the server declines it.
      final encoders = <String>[
        if (videoCodec is String && videoCodec.toLowerCase().contains('hevc')) 'hevc',
        if (videoCodec is String && videoCodec.toLowerCase() == 'h265') 'hevc',
        'h264',
      ];
      for (final encoder in encoders.toSet()) {
        final play = await _postSigned(httpClient, baseUrl, accessToken, _playEndpoint, {
          'media_guid': itemId,
          'video_guid': videoGuid is String ? videoGuid : '',
          'video_encoder': encoder,
          'resolution': quality?['resolution'] ?? '',
          'bitrate': quality?['bitrate'] ?? 0,
          'startTimestamp': 0,
          'audio_encoder': 'aac',
          'audio_guid': audio?['guid'] is String ? audio!['guid'] : '',
          'subtitle_guid': _noSubtitle,
          'channels': channels,
        });
        final link = play?['play_link'];
        if (link is String && link.trim().isNotEmpty) {
          final trimmed = link.trim();
          return trimmed.startsWith('http') ? trimmed : '$baseUrl$trimmed';
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  /// Surround channel count for the transcode. FnMOV muxes one audio track
  /// into the HLS, so asking for the source's own layout keeps surround sound
  /// that the AAC encoder can carry.
  static int _channelsFor(Map? audio) {
    final channels = audio?['channels'];
    if (channels is num) return channels.toInt().clamp(1, 6);
    return 2;
  }

  /// POSTs a signed request to FnMOV and returns the `data` object, or null
  /// when the server did not answer with `code: 0`.
  static Future<Map<String, dynamic>?> _postSigned(
    http.Client client,
    String baseUrl,
    String accessToken,
    String path,
    Map<String, Object?> payload,
  ) async {
    final body = jsonEncode(payload);
    final nonce = (100000 + _random.nextInt(900000)).toString();
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final authx = buildAuthx(body: body, nonce: nonce, timestamp: timestamp, path: path);
    final response = await client
        .post(
          Uri.parse('$baseUrl$path'),
          headers: {
            'Authorization': accessToken,
            'Content-Type': 'application/json',
            'authx': authx,
            'X-Trim-Client': 'web',
            'X-Trim-Client-Version': _clientVersion,
          },
          body: body,
        )
        .timeout(MediaServerTimeouts.jellyfinProbe);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['code'] != 0) return null;
    final data = decoded['data'];
    return data is Map<String, dynamic> ? data : null;
  }

  /// Builds the `authx` header value. Kept pure for tests so the protocol
  /// vector can be pinned without a live FnMOV server.
  @visibleForTesting
  static String buildAuthx({
    required String body,
    required String nonce,
    required String timestamp,
    required String path,
  }) {
    final bodyHash = md5.convert(utf8.encode(body)).toString();
    final signature = md5
        .convert(utf8.encode('${_signatureSecret}_${path}_${nonce}_${timestamp}_${bodyHash}_$_signatureApiKey'))
        .toString();
    return 'nonce=$nonce&timestamp=$timestamp&sign=$signature';
  }
}
