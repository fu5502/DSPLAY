import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/media/media_backend.dart';
import 'package:dsplay/media/media_item.dart';
import 'package:dsplay/media/media_kind.dart';
import 'package:dsplay/media/media_version.dart';
import 'package:dsplay/media/movie_copy_merge.dart';

import '../test_helpers/media_items.dart';

MediaItem _movie(String id, {String? tmdb, String? imdb, List<MediaVersion>? versions, String? path}) => testMediaItem(
  id: id,
  backend: MediaBackend.jellyfin,
  kind: MediaKind.movie,
  title: '深度安静',
  year: 2026,
  mediaVersions: versions,
  raw: {
    'ProviderIds': {'Tmdb': ?tmdb, 'Imdb': ?imdb},
    'Path': ?path,
  },
);

void main() {
  group('mergeDuplicateMovieCopies', () {
    test('keeps one row and keys each version by the row that owns the file', () {
      final merged = mergeDuplicateMovieCopies([
        _movie(
          'local',
          tmdb: '1239037',
          versions: const [MediaVersion(id: 'source-a', height: 2160)],
        ),
        _movie(
          'strm',
          tmdb: '1239037',
          versions: const [MediaVersion(id: 'source-b', height: 1080)],
        ),
      ]);

      expect(merged, hasLength(1));
      expect(merged.single.id, 'local');
      // Version ids are item ids, not source ids: playback resolves the file
      // from the item, so this is what makes a copy reachable at all.
      expect(merged.single.mediaVersions?.map((version) => version.id), ['local', 'strm']);
      expect(merged.single.mediaVersions?.map((version) => version.height), [2160, 1080]);
    });

    test('keeps both copies when the server reuses one MediaSource id', () {
      // FnMOV reports the same MediaSource.Id on every copy of a movie while
      // each row resolves its own file. Deduplicating by source id would drop
      // the second file entirely.
      final merged = mergeDuplicateMovieCopies([
        _movie(
          'a',
          imdb: 'tt36354070',
          versions: const [MediaVersion(id: 'same-source', height: 2160)],
          path: '/media/深度安静 (2026) - 2160p.mkv',
        ),
        _movie(
          'b',
          imdb: 'tt36354070',
          versions: const [MediaVersion(id: 'same-source', height: 2160)],
          path: '/media/深度安静.2026.2160p.AAC-UBWEB.mkv',
        ),
      ]);

      expect(merged, hasLength(1));
      expect(merged.single.mediaVersions?.map((version) => version.id), ['a', 'b']);
      // The copies usually share resolution and codec, so the file name is
      // what tells them apart in the picker.
      expect(merged.single.mediaVersions?.map((version) => version.description), [
        '深度安静 (2026) - 2160p.mkv',
        '深度安静.2026.2160p.AAC-UBWEB.mkv',
      ]);
    });

    test('merges transitively when rows bridge TMDB and IMDb ids', () {
      final merged = mergeDuplicateMovieCopies([
        _movie('a', tmdb: '1239037'),
        _movie('b', tmdb: '1239037', imdb: 'tt36354070'),
        _movie('c', imdb: 'tt36354070'),
      ]);

      expect(merged, hasLength(1));
      expect(merged.single.id, 'a');
      // Rows without MediaSources still represent a file, so each contributes
      // a version rather than disappearing from the picker.
      expect(merged.single.mediaVersions?.map((version) => version.id), ['a', 'b', 'c']);
    });

    test('never merges rows without a strong external id', () {
      final merged = mergeDuplicateMovieCopies([_movie('a'), _movie('b')]);

      expect(merged.map((item) => item.id), ['a', 'b']);
    });

    test('does not merge different external ids', () {
      final merged = mergeDuplicateMovieCopies([_movie('a', tmdb: '1'), _movie('b', tmdb: '2')]);

      expect(merged, hasLength(2));
    });
  });

  test('hasDuplicateMovieCopies detects a repeated external id only', () {
    expect(hasDuplicateMovieCopies([_movie('a', tmdb: '1'), _movie('b', tmdb: '1')]), isTrue);
    expect(hasDuplicateMovieCopies([_movie('a'), _movie('b')]), isFalse);
  });

  group('dedupeMovieRows', () {
    Map<String, Object?> row(String id, {String? tmdb, String? imdb, String type = 'Movie'}) => {
      'Id': id,
      'Name': '深度安静',
      'Type': type,
      'ProviderIds': {'Tmdb': ?tmdb, 'Imdb': ?imdb},
    };

    test('collapses copies and keeps the first row in place', () {
      final rows = dedupeMovieRows([
        row('a', tmdb: '1239037'),
        row('b', tmdb: '1239037'),
        row('other', tmdb: '1549824'),
      ]);

      expect(rows.map((r) => r['Id']), ['a', 'other']);
    });

    test('leaves rows alone when nothing repeats', () {
      final rows = dedupeMovieRows([row('a', tmdb: '1'), row('b', tmdb: '2')]);

      expect(rows.map((r) => r['Id']), ['a', 'b']);
    });

    test('never groups a non-movie row that repeats an id', () {
      final rows = dedupeMovieRows([
        row('a', tmdb: '1239037', type: 'Series'),
        row('b', tmdb: '1239037', type: 'Series'),
      ]);

      expect(rows.map((r) => r['Id']), ['a', 'b']);
    });

    test('never groups rows without a strong external id', () {
      final rows = dedupeMovieRows([row('a'), row('b')]);

      expect(rows.map((r) => r['Id']), ['a', 'b']);
    });

    test('groups rows that bridge TMDB and IMDb', () {
      final rows = dedupeMovieRows([
        row('a', tmdb: '1239037'),
        row('b', tmdb: '1239037', imdb: 'tt36354070'),
        row('c', imdb: 'tt36354070'),
      ]);

      expect(rows.map((r) => r['Id']), ['a']);
    });
  });
}
