import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ttplay/media/library_query.dart';
import 'package:ttplay/media/media_kind.dart';
import 'package:ttplay/services/jellyfin_client.dart';

import '../test_helpers/backend_client_fixtures.dart';

Map<String, Object?> _movie(
  String id,
  String name,
  String tmdb,
  String imdb, {
  List<Map<String, Object?>> sources = const [],
}) => {
  'Id': id,
  'Name': name,
  'Type': 'Movie',
  'ProviderIds': {'Tmdb': tmdb, 'Imdb': imdb},
  if (sources.isNotEmpty) 'MediaSources': sources,
};

Map<String, Object?> _source(String id, int height, {String? path}) => {
  'Id': id,
  'Container': 'mkv',
  'Path': ?path,
  'MediaStreams': [
    {'Type': 'Video', 'Index': 0, 'Codec': 'hevc', 'Height': height, 'Width': (height * 16 / 9).round()},
  ],
};

void main() {
  test('a movie library collapses duplicate ProviderIds and serves stable pages', () async {
    var requests = 0;
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://jf.example.com'),
      httpClient: MockClient((request) async {
        requests++;
        if (request.url.path == '/Users/user-1/Items/copy-a') {
          return http.Response(
            jsonEncode(_movie('copy-a', '深度安静', '1239037', 'tt36354070', sources: [_source('source-a', 2160)])),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, '/Items');
        final limit = int.parse(request.url.queryParameters['Limit'] ?? '0');
        final start = int.parse(request.url.queryParameters['StartIndex'] ?? '0');
        if (limit < 200) {
          return http.Response(
            jsonEncode({
              'Items': [
                _movie('copy-a', '深度安静', '1239037', 'tt36354070'),
                _movie('copy-b', '深度安静', '1239037', 'tt36354070'),
              ],
              'TotalRecordCount': 3,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'Items': [
              _movie('copy-a', '深度安静', '1239037', 'tt36354070', sources: [_source('source-a', 2160)]),
              _movie('copy-b', '深度安静', '1239037', 'tt36354070', sources: [_source('source-b', 1080)]),
              _movie('other', '门牙', '1549824', 'tt42338073', sources: [_source('source-c', 2160)]),
            ],
            'TotalRecordCount': 3,
            'StartIndex': start,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final first = await client.fetchLibraryPagedContent(
      'movies',
      query: const LibraryQuery(offset: 0, limit: 2),
      libraryKind: MediaKind.movie,
    );

    expect(first.items.map((item) => item.id), ['copy-a', 'other']);
    expect(first.totalCount, 2);

    final requestsAfterFirstPage = requests;
    final second = await client.fetchLibraryPagedContent(
      'movies',
      query: const LibraryQuery(offset: 1, limit: 2),
      libraryKind: MediaKind.movie,
    );

    expect(second.items.map((item) => item.id), ['other']);
    expect(second.totalCount, 2);
    expect(requests, requestsAfterFirstPage, reason: 'the deduped library is cached');

    final detail = await client.fetchItem('copy-a');
    // Version ids are the owning row's item ids: the copies share one
    // `MediaSource.Id` on servers that list a movie once per folder, so only
    // the item id identifies a file.
    expect(detail?.mediaVersions?.map((version) => version.id), ['copy-a', 'copy-b']);
  });

  test('a multi-type browse still collapses copies and plays the selected one', () async {
    // FnMOV reports movie folders with no CollectionType, so the browse query
    // carries several item types at once and the server answers a multi-type
    // list with nothing. The dedupe pass has to run on the rows that actually
    // came back, not on the query's declared types.
    final requestedPaths = <String>[];
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        requestedPaths.add(request.url.path);
        final query = request.url.queryParameters;
        final types = query['includeItemTypes'] ?? query['IncludeItemTypes'] ?? '';
        if (request.url.path == '/Users/user-1/Items/copy-b') {
          return http.Response(
            jsonEncode({
              ..._movie(
                'copy-b',
                '深度安静',
                '1239037',
                'tt36354070',
                sources: [_source('shared', 2160, path: '/media/深度安静.AAC-UBWEB.mkv')],
              ),
              'Path': '/media/深度安静.AAC-UBWEB.mkv',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/Users/user-1/Items/copy-a') {
          return http.Response(
            jsonEncode({
              ..._movie(
                'copy-a',
                '深度安静',
                '1239037',
                'tt36354070',
                sources: [_source('shared', 2160, path: '/media/深度安静 (2026) - 2160p.mkv')],
              ),
              'Path': '/media/深度安静 (2026) - 2160p.mkv',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (types.contains(',')) {
          return http.Response(
            jsonEncode({'Items': const [], 'TotalRecordCount': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'Items': [
              {
                ..._movie(
                  'copy-a',
                  '深度安静',
                  '1239037',
                  'tt36354070',
                  sources: [_source('shared', 2160, path: '/media/深度安静 (2026) - 2160p.mkv')],
                ),
                'Path': '/media/深度安静 (2026) - 2160p.mkv',
              },
              {
                ..._movie(
                  'copy-b',
                  '深度安静',
                  '1239037',
                  'tt36354070',
                  sources: [_source('shared', 2160, path: '/media/深度安静.AAC-UBWEB.mkv')],
                ),
                'Path': '/media/深度安静.AAC-UBWEB.mkv',
              },
            ],
            'TotalRecordCount': 2,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final page = await client.fetchLibraryPagedContent(
      'movies',
      query: const LibraryQuery(offset: 0, limit: 50, includeKinds: [MediaKind.movie, MediaKind.show]),
    );

    expect(page.items.map((item) => item.id), ['copy-a']);
    expect(page.totalCount, 1);
    // Both copies survive as versions even though the server gave them one
    // shared MediaSource id.
    expect(page.items.single.mediaVersions?.map((version) => version.id), ['copy-a', 'copy-b']);

    // Selecting the second copy has to resolve against that copy's own row.
    final bundle = await client.fetchPlaybackBundle('copy-a', sourceId: 'copy-b');
    expect(bundle?.selectedSource['Path'], '/media/深度安静.AAC-UBWEB.mkv');
    expect(requestedPaths, contains('/Users/user-1/Items/copy-b'));
  });

  test('FnMOV camelCase fallback and multi-type rejection are handled', () async {
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        final query = request.url.queryParameters;
        final lowerCase = query.containsKey('limit') && !query.containsKey('Limit');
        final types = query['includeItemTypes'] ?? query['IncludeItemTypes'] ?? '';
        if (!lowerCase || types.contains(',') || types.isEmpty) {
          return http.Response(
            jsonEncode({'Items': const [], 'TotalRecordCount': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        final limit = int.parse(query['limit'] ?? '0');
        return http.Response(
          jsonEncode({
            'Items': [
              _movie('copy-a', '深度安静', '1239037', 'tt36354070', sources: [_source('source-a', 2160)]),
              _movie('copy-b', '深度安静', '1239037', 'tt36354070', sources: [_source('source-b', 1080)]),
            ],
            'TotalRecordCount': 2,
            if (limit >= 200) 'StartIndex': int.parse(query['startIndex'] ?? '0'),
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final page = await client.fetchLibraryPagedContent('movies', query: const LibraryQuery(offset: 0, limit: 50));

    expect(page.items.map((item) => item.id), ['copy-a']);
    expect(page.totalCount, 1);
  });

  test('the Recently Added hub row collapses copies and resolves the selected one', () async {
    // The Recommended tab's row is a different endpoint from library browse
    // (`/Items/Latest`), so it needs the same collapse — otherwise the row
    // shows one card per physical folder.
    final requestedPaths = <String>[];
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/Users/user-1/Items/Latest') {
          return http.Response(
            jsonEncode([
              {
                ..._movie(
                  'copy-a',
                  '深度安静',
                  '1239037',
                  'tt36354070',
                  sources: [_source('shared', 2160, path: '/media/深度安静 (2026) - 2160p.mkv')],
                ),
                'Path': '/media/深度安静 (2026) - 2160p.mkv',
              },
              {
                ..._movie(
                  'copy-b',
                  '深度安静',
                  '1239037',
                  'tt36354070',
                  sources: [_source('shared', 2160, path: '/media/深度安静.AAC-UBWEB.mkv')],
                ),
                'Path': '/media/深度安静.AAC-UBWEB.mkv',
              },
              {
                ..._movie('other', '门牙', '1549824', 'tt42338073', sources: [_source('other-src', 2160)]),
                'Path': '/media/门牙.mkv',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/Users/user-1/Items/copy-b') {
          return http.Response(
            jsonEncode({
              ..._movie(
                'copy-b',
                '深度安静',
                '1239037',
                'tt36354070',
                sources: [_source('shared', 2160, path: '/media/深度安静.AAC-UBWEB.mkv')],
              ),
              'Path': '/media/深度安静.AAC-UBWEB.mkv',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'Items': const [], 'TotalRecordCount': 0}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final hubs = await client.fetchLibraryHubs('movies', libraryName: '华语电影', limit: 12, includePlaybackHubs: false);

    final recent = hubs.firstWhere((hub) => hub.identifier?.endsWith('.recent') ?? false);
    expect(recent.items.map((item) => item.id), ['copy-a', 'other']);
    // The collapsed copy stays reachable as a version of the surviving card.
    expect(recent.items.first.mediaVersions?.map((version) => version.id), ['copy-a', 'copy-b']);

    final bundle = await client.fetchPlaybackBundle('copy-a', sourceId: 'copy-b');
    expect(bundle?.selectedSource['Path'], '/media/深度安静.AAC-UBWEB.mkv');
    expect(requestedPaths, contains('/Users/user-1/Items/copy-b'));
  });
}
