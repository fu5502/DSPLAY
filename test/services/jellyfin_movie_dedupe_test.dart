import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/media/library_query.dart';
import 'package:dsplay/media/media_kind.dart';
import 'package:dsplay/services/jellyfin_client.dart';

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

Map<String, Object?> _episode(String id, String name, String seriesId, int index) => {
  'Id': id,
  'Name': name,
  'Type': 'Episode',
  'SeriesId': seriesId,
  'ParentId': seriesId,
  'ParentIndexNumber': 1,
  'IndexNumber': index,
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

  test('an FnMOV show library browses the movie+show union as Video', () async {
    // FnMOV views carry no CollectionType, so Browse asks for a movie+show
    // union. The server rejects a multi-type list, and probing one type at a
    // time picked Movie first — a show library with one stray movie then
    // looked like a single-item library. `Video` is FnMOV's library-wide
    // superset and returns every title.
    final requestedTypes = <String>[];
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        final query = request.url.queryParameters;
        final types = query['includeItemTypes'] ?? query['IncludeItemTypes'] ?? '';
        requestedTypes.add(types);
        if (types == 'Video') {
          return http.Response(
            jsonEncode({
              'Items': [
                _movie('movie-1', '孤勇者', '1', 'tt1'),
                for (var i = 0; i < 22; i++) {'Id': 'series-$i', 'Name': '国产剧 $i', 'Type': 'Series'},
              ],
              'TotalRecordCount': 23,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'Items': [_movie('movie-1', '孤勇者', '1', 'tt1')],
            'TotalRecordCount': 1,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final page = await client.fetchLibraryPagedContent(
      'shows',
      query: const LibraryQuery(offset: 0, limit: 100, includeKinds: [MediaKind.movie, MediaKind.show]),
    );

    expect(requestedTypes, contains('Video'));
    expect(requestedTypes, isNot(contains('Movie,Series')));
    expect(page.items, hasLength(23));
    expect(page.items.where((item) => item.kind == MediaKind.show), hasLength(22));
    expect(page.totalCount, 23);
  });

  test('an FnMOV container expands its playable leaves one type at a time', () async {
    // FnMOV answers `Movie,Episode,Audio` with nothing, so play-all and
    // downloads used to come back empty. Episodes and movies are queried
    // separately and merged.
    final requestedTypes = <String>[];
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        final query = request.url.queryParameters;
        final types = query['IncludeItemTypes'] ?? query['includeItemTypes'] ?? '';
        requestedTypes.add(types);
        final items = switch (types) {
          'Episode' => [for (var i = 0; i < 3; i++) _episode('ep-$i', '第 ${i + 1} 集', 'show-1', i + 1)],
          'Movie' => [_movie('movie-1', '孤勇者', '1', 'tt1')],
          _ => const <Map<String, Object?>>[],
        };
        return http.Response(
          jsonEncode({'Items': items, 'TotalRecordCount': items.length}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final leaves = await client.fetchPlayableDescendants('show-1');

    expect(requestedTypes, isNot(contains('Movie,Episode,Audio')));
    expect(leaves.map((item) => item.id), ['ep-0', 'ep-1', 'ep-2', 'movie-1']);
    expect(leaves.where((item) => item.kind == MediaKind.episode), hasLength(3));
  });

  test('an FnMOV library shuffle draws movies and episodes, never Series rows', () async {
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        final query = request.url.queryParameters;
        final types = query['IncludeItemTypes'] ?? query['includeItemTypes'] ?? '';
        expect(query['SortBy'], 'Random');
        final items = switch (types) {
          'Movie' => [_movie('movie-1', '孤勇者', '1', 'tt1'), _movie('movie-2', '门牙', '2', 'tt2')],
          'Episode' => [_episode('ep-1', '第 1 集', 'show-1', 1), _episode('ep-2', '第 2 集', 'show-1', 2)],
          _ => const <Map<String, Object?>>[],
        };
        return http.Response(
          jsonEncode({'Items': items, 'TotalRecordCount': items.length}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final items = await client.fetchRandomLibraryVideos('shows', limit: 3);

    expect(items.map((item) => item.id), ['movie-1', 'ep-1', 'movie-2']);
    expect(items.any((item) => item.kind == MediaKind.show), isFalse);
  });

  test('an FnMOV show pages episodes under one resolved leaf type', () async {
    final requests = <String>[];
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        final query = request.url.queryParameters;
        final types = query['IncludeItemTypes'] ?? query['includeItemTypes'] ?? '';
        final start = int.parse(query['StartIndex'] ?? '0');
        final limit = int.parse(query['Limit'] ?? '0');
        requests.add('$types:$start:$limit');
        final all = [for (var i = 0; i < 5; i++) _episode('ep-$i', '第 ${i + 1} 集', 'show-1', i + 1)];
        final slice = types == 'Episode' ? all.skip(start).take(limit).toList() : const <Map<String, Object?>>[];
        return http.Response(
          jsonEncode({'Items': slice, 'TotalRecordCount': types == 'Episode' ? 5 : 0}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);

    final page = await client.fetchPlayableDescendantsPage('show-1', start: 2, size: 2);

    expect(page.items.map((item) => item.id), ['ep-2', 'ep-3']);
    expect(page.totalCount, 5);
    expect(requests, ['Episode:0:1', 'Episode:2:2']);
  });

  test('FnMOV movie copies get their file sizes from the web-player API', () async {
    // FnMOV never puts `Size` on MediaSources, so a two-copy movie used to
    // show two indistinguishable picker rows. The `/stream` call its own web
    // player makes reports `file_stream.size`; `withVersionFileSizes` reads it
    // per owning row.
    const copyASize = 3 * 1024 * 1024 * 1024;
    const copyBSize = 1536 * 1024 * 1024;
    final postedGuids = <String>[];
    Map<String, Object?> movieRow(String id, String path) => {
      ..._movie(id, '深度安静', '1239037', 'tt0000001', sources: [_source('shared', 2160, path: path)]),
      'Path': path,
    };
    final client = JellyfinClient.forTesting(
      connection: testJellyfinConnection(baseUrl: 'https://fnmov.example:8005', serverName: 'FnMOV'),
      httpClient: MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/v/api/v1/stream') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final guid = body['media_guid'] as String;
          postedGuids.add(guid);
          final size = guid == 'copy-a' ? copyASize : copyBSize;
          return http.Response(
            jsonEncode({
              'code': 0,
              'data': {
                'file_stream': {'size': size},
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/Users/user-1/Items/copy-a') {
          return http.Response(
            jsonEncode(movieRow('copy-a', '/media/深度安静 (2026) - 2160p.mkv')),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, '/Items');
        final rows = [
          movieRow('copy-a', '/media/深度安静 (2026) - 2160p.mkv'),
          movieRow('copy-b', '/media/深度安静.AAC-UBWEB.mkv'),
        ];
        return http.Response(
          jsonEncode({'Items': rows, 'TotalRecordCount': 2}),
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
    expect(page.items.single.mediaVersions, hasLength(2));

    final detail = await client.fetchItem('copy-a');
    final versions = detail!.mediaVersions!;
    expect(versions.map((version) => version.sizeLabel), [isNull, isNull]);

    final enriched = await client.withVersionFileSizes(detail, versions);

    expect(enriched.map((version) => version.sizeLabel), ['3.00 GB', '1.50 GB']);
    expect(postedGuids.toSet(), {'copy-a', 'copy-b'});
    expect(enriched.map((version) => version.parts.single.sizeBytes), [copyASize, copyBSize]);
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
