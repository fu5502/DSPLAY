import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/services/fnmov_playback_api.dart';

void main() {
  group('FnMovPlaybackApi.buildAuthx', () {
    test('matches the FnMOV web-client protocol vector', () {
      final authx = FnMovPlaybackApi.buildAuthx(
        body: '{"media_guid":"item-1","ip":"ip","header":{"User-Agent":["DSplay"]}}',
        nonce: '123456',
        timestamp: '1700000000000',
        path: '/v/api/v1/stream',
      );

      expect(authx, 'nonce=123456&timestamp=1700000000000&sign=6c210c5fea606bbd4a134731e8f17073');
    });
  });

  group('FnMovPlaybackApi.resolveDirectUrl', () {
    test('returns the direct link FnMOV resolves for a .strm item', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'code': 0,
            'data': {
              'direct_link_qualities': [
                {'url': 'http://media.example/direct.mkv', 'is_m3u8': false},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final url = await FnMovPlaybackApi.resolveDirectUrl(
        baseUrl: 'http://fnmov.example:8005',
        accessToken: 'token-1',
        itemId: 'item-1',
        client: client,
      );

      expect(url, 'http://media.example/direct.mkv');
      expect(captured.url.toString(), 'http://fnmov.example:8005/v/api/v1/stream');
      expect(captured.headers['Authorization'], 'token-1');
      expect(captured.headers['X-Trim-Client'], 'web');
      expect(captured.headers['X-Trim-Client-Version'], '640');
      expect(captured.headers['authx'], startsWith('nonce='));
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['media_guid'], 'item-1');
      expect(body['header'], {
        'User-Agent': ['DSplay'],
      });
    });

    test('returns null for an ordinary Jellyfin server', () async {
      final client = MockClient((_) async => http.Response('not found', 404));

      final url = await FnMovPlaybackApi.resolveDirectUrl(
        baseUrl: 'https://jellyfin.example',
        accessToken: 'token-1',
        itemId: 'item-1',
        client: client,
      );

      expect(url, isNull);
    });
  });

  group('FnMovPlaybackApi.resolveDiscImageHlsUrl', () {
    MockClient server(List<http.Request> seen, {int playCode = 0, Object? playLink = '/v/media/hls/master.m3u8'}) {
      return MockClient((request) async {
        seen.add(request);
        if (request.url.path == '/v/api/v1/stream') {
          return http.Response(
            jsonEncode({
              'code': 0,
              'data': {
                'video_stream': {'guid': 'video-guid', 'codec_name': 'hevc'},
                'audio_streams': [
                  {'guid': 'audio-0', 'channels': 8},
                  {'guid': 'audio-1', 'channels': 2},
                ],
                'qualities': [
                  {'bitrate': 45000000, 'resolution': '2160'},
                  {'bitrate': 8000000, 'resolution': '1080'},
                  {'bitrate': 4000000, 'resolution': '720'},
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'code': playCode,
            'data': playLink == null ? null : {'play_link': playLink},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
    }

    test('returns the absolutized HLS link of the requested rendition', () async {
      final seen = <http.Request>[];
      final url = await FnMovPlaybackApi.resolveDiscImageHlsUrl(
        baseUrl: 'http://fnmov.example:8005',
        accessToken: 'token-1',
        itemId: 'item-1',
        maxBitrateBps: 5000000,
        audioListIndex: 1,
        client: server(seen),
      );

      expect(url, 'http://fnmov.example:8005/v/media/hls/master.m3u8');
      final playBody = jsonDecode(seen.last.body) as Map<String, dynamic>;
      expect(playBody['media_guid'], 'item-1');
      expect(playBody['video_guid'], 'video-guid');
      // hevc sources are asked for in hevc so the server can remux.
      expect(playBody['video_encoder'], 'hevc');
      // 8 Mbps exceeds the 5 Mbps cap; 4 Mbps is the first that fits.
      expect(playBody['bitrate'], 4000000);
      expect(playBody['resolution'], '720');
      expect(playBody['audio_encoder'], 'aac');
      expect(playBody['audio_guid'], 'audio-1');
      expect(playBody['channels'], 2);
      expect(playBody['subtitle_guid'], '_no_display_');
    });

    test('keeps the largest rendition when no cap is given', () async {
      final seen = <http.Request>[];
      await FnMovPlaybackApi.resolveDiscImageHlsUrl(
        baseUrl: 'http://fnmov.example:8005',
        accessToken: 'token-1',
        itemId: 'item-1',
        client: server(seen),
      );

      final playBody = jsonDecode(seen.last.body) as Map<String, dynamic>;
      expect(playBody['bitrate'], 45000000);
      expect(playBody['resolution'], '2160');
      // Surround is capped to what the AAC encoder can carry.
      expect(playBody['channels'], 6);
    });

    test('returns null when FnMOV declines the play request', () async {
      final seen = <http.Request>[];
      final url = await FnMovPlaybackApi.resolveDiscImageHlsUrl(
        baseUrl: 'http://fnmov.example:8005',
        accessToken: 'token-1',
        itemId: 'item-1',
        client: server(seen, playCode: 8192, playLink: null),
      );

      expect(url, isNull);
    });
  });
}
