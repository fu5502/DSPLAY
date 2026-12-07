import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/media/ids.dart';
import 'package:ttplay/media/media_backend.dart';
import 'package:ttplay/media/media_item.dart';
import 'package:ttplay/media/media_kind.dart';
import 'package:ttplay/media/media_person.dart';
import 'package:ttplay/media/search_hit.dart';
import 'package:ttplay/utils/search_relevance.dart';

import '../test_helpers/media_items.dart';

void main() {
  group('normalizeSearchText', () {
    test('normalizes canonical, compatibility, separator, and typography variants', () {
      expect(normalizeSearchText('Amélie'), normalizeSearchText('Ame\u0301lie'));
      expect(normalizeSearchText('Ａｍｅｌｉｅ'), normalizeSearchText('Amelie'));
      expect(normalizeSearchText('Spider\u00a0Man'), normalizeSearchText('Spider Man'));

      final expected = normalizeSearchText('Spider Man');
      for (final value in ['Spider-Man', 'Spider‑Man', 'Spider–Man', 'Spider—Man']) {
        expect(normalizeSearchText(value), expected, reason: value);
      }
    });

    test('preserves accents and script-significant marks', () {
      expect(normalizeSearchText('Cafe'), isNot(normalizeSearchText('Café')));
      expect(normalizeSearchText('Café'), normalizeSearchText('Cafe\u0301'));
      expect(normalizeSearchText('क'), isNot(normalizeSearchText('कि')));
      expect(normalizeSearchText('कि'), contains('ि'));
    });
  });

  group('media search ranking', () {
    test('does not give an English-only leading article bonus', () {
      final items = [
        testMediaItem(id: 'the', title: 'The Boys'),
        testMediaItem(id: 'les', title: 'Les Boys'),
        testMediaItem(id: 'los', title: 'Los Boys'),
      ];

      expect(_ids(rankMediaSearchResults(items, 'Boys')), ['the', 'les', 'los']);
      expect(_ids(rankMediaSearchResults(items.reversed.toList(), 'Boys')), ['los', 'les', 'the']);
    });

    test('keeps exact titles above longer prefixes', () {
      final items = [
        testMediaItem(id: 'longer', title: 'The Boys in the Boat'),
        testMediaItem(id: 'exact', title: 'The Boys'),
      ];

      expect(_ids(rankMediaSearchResults(items, 'The Boys')), ['exact', 'longer']);
    });

    test('preserves nullable-field weighting', () {
      final items = [
        testMediaItem(id: 'parent', parentTitle: 'Target'),
        testMediaItem(id: 'original', originalTitle: 'Target'),
      ];

      expect(_ids(rankMediaSearchResults(items, 'Target')), ['original', 'parent']);
    });
  });

  group('rankMediaSearchResults', () {
    test('ranks equivalent query forms identically and preserves normalized ties', () {
      final items = [
        testMediaItem(id: 'first', title: 'Spider-Man'),
        testMediaItem(id: 'second', title: 'Spider‑Man'),
        testMediaItem(id: 'third', title: 'Spider Man Returns'),
        testMediaItem(id: 'accented', title: 'Amélie'),
        testMediaItem(id: 'decomposed', title: 'Ame\u0301lie'),
      ];

      final asciiOrder = _ids(rankMediaSearchResults(items, 'Spider Man'));
      final compatibilityOrder = _ids(rankMediaSearchResults(items, 'Ｓｐｉｄｅｒ　Ｍａｎ'));
      final typographicOrder = _ids(rankMediaSearchResults(items, 'Spider—Man'));

      expect(compatibilityOrder, asciiOrder);
      expect(typographicOrder, asciiOrder);
      expect(asciiOrder.take(2), ['first', 'second']);
      expect(_ids(rankMediaSearchResults(items, 'Spider Man', limit: 1)), ['first']);
      expect(_ids(rankMediaSearchResults(items, 'Amélie')).take(2), ['accented', 'decomposed']);
    });

    test('bounded selection matches the unbounded full ordering for a large input', () {
      final items = <MediaItem>[
        for (var i = 0; i < 1000; i++)
          testMediaItem(
            id: 'item-$i',
            title: switch (i) {
              999 => 'Target',
              _ when i % 137 == 0 => 'Target result $i',
              _ when i % 41 == 0 => 'A Target result $i',
              _ => 'Candidate $i',
            },
          ),
      ];
      final expected = _fullyRankedIds(items, 'Target').take(100).toList();

      expect(_ids(rankMediaSearchResults(items, 'Target', limit: 100)), expected);
      expect(expected.first, 'item-999');
    });

    test('retains the earliest items when an equal-score run crosses the cap', () {
      final items = [for (var i = 0; i < 150; i++) testMediaItem(id: 'tie-$i', title: 'Same title')];

      expect(_ids(rankMediaSearchResults(items, 'Same title', limit: 100)), [for (var i = 0; i < 100; i++) 'tie-$i']);
    });

    test('preserves limit boundaries, full ordering, and empty-query input order', () {
      final items = [
        testMediaItem(id: 'prefix', title: 'Target Extended'),
        testMediaItem(id: 'exact', title: 'Target'),
        testMediaItem(id: 'contains', title: 'A Target Story'),
      ];
      final expected = _fullyRankedIds(items, 'Target');

      expect(rankMediaSearchResults(items, 'Target', limit: 0), isEmpty);
      expect(_ids(rankMediaSearchResults(items, 'Target', limit: 1)), ['exact']);
      expect(_ids(rankMediaSearchResults(items, 'Target', limit: items.length)), expected);
      expect(_ids(rankMediaSearchResults(items, 'Target', limit: items.length + 5)), expected);
      expect(_ids(rankMediaSearchResults(items, 'Target')), expected);
      expect(_ids(rankMediaSearchResults(items, '— ‑ !!!', limit: 2)), ['prefix', 'exact']);
    });

    test('keeps the negative-limit failure contract', () {
      final items = [testMediaItem(title: 'Target')];

      expect(() => rankMediaSearchResults(items, 'Target', limit: -1), throwsRangeError);
      expect(() => rankMediaSearchResults(items, '!!!', limit: -1), throwsRangeError);
    });
  });

  group('rankSearchHits', () {
    test('a title outranks people whose names match the query the same way', () {
      // Every candidate starts with "Rick"; the shorter names earn the larger
      // closeness bonus, so at a title's full weight the actors came first.
      final hits = <SearchHit>[
        PersonSearchHit(_person('rick-zahn', 'Rick Zahn')),
        PersonSearchHit(_person('rick-james', 'Rick James')),
        MediaSearchHit(testMediaItem(id: 'rick-and-morty', kind: MediaKind.show, title: 'Rick and Morty')),
      ];

      expect(_hitIds(rankSearchHits(hits, 'Rick')).first, 'rick-and-morty');
    });

    test('an exact name and a name prefix still beat weaker title matches', () {
      final exactName = <SearchHit>[
        MediaSearchHit(testMediaItem(id: 'portrait', title: 'Christoph Waltz: Portrait of an Actor')),
        PersonSearchHit(_person('waltz', 'Christoph Waltz')),
      ];
      final namePrefix = <SearchHit>[
        MediaSearchHit(testMediaItem(id: 'variations', title: 'The Nolan Variations')),
        PersonSearchHit(_person('north', 'Nolan North')),
      ];

      expect(_hitIds(rankSearchHits(exactName, 'Christoph Waltz')), ['waltz', 'portrait']);
      expect(_hitIds(rankSearchHits(namePrefix, 'Nolan')), ['north', 'variations']);
    });
  });

  group('Chinese pinyin initial and full-pinyin search ranking', () {
    test('ranks exact pinyin initials KT first ahead of prefixes and ignores foreign intra-word noise', () {
      final items = [
        testMediaItem(id: 'conan', title: '名侦探柯南', originalTitle: 'Detektiv Conan'),
        testMediaItem(id: 'livingroom', title: '客厅大作战'),
        testMediaItem(id: 'kai-ting-day', title: '开庭日'),
        testMediaItem(id: 'kai-ting', title: '开庭'),
      ];

      final ranked = _ids(rankMediaSearchResults(items, 'KT'));
      expect(ranked.first, 'kai-ting');
      expect(ranked.indexOf('kai-ting-day'), lessThan(ranked.indexOf('livingroom')));
      expect(scoreCatalogEntryForSearch('KT', title: '名侦探柯南', aliases: 'Detektiv Conan\n名侦探柯南'), 0);
      expect(scoreCatalogEntryForSearch('KT', title: '指环王：力量之戒', aliases: 'Maktens ringar'), 0);
      expect(scoreCatalogEntryForSearch('KT', title: '挽救计划', aliases: 'Projekt Hail Mary'), 0);
      expect(scoreCatalogEntryForSearch('KT', title: '开庭'), 880);
    });

    test('supports full pinyin, mixed alphanumeric titles, and multi-pronunciation polyphones', () {
      final items = [
        testMediaItem(id: 'qhd', title: '请回答1988'),
        testMediaItem(id: 'zhw1', title: '指环王：力量之戒'),
        testMediaItem(id: 'f1', title: 'F1：狂飙飞车'),
        testMediaItem(id: 'kt', title: '开庭'),
        testMediaItem(id: 'changan', title: '长安三万里'),
        testMediaItem(id: 'chongqing', title: '重庆森林'),
      ];

      expect(_ids(rankMediaSearchResults(items, 'kaiting')).first, 'kt');
      expect(_ids(rankMediaSearchResults(items, 'ZHW')).first, 'zhw1');
      expect(_ids(rankMediaSearchResults(items, 'QHD1988')).first, 'qhd');
      expect(_ids(rankMediaSearchResults(items, 'QHD')).first, 'qhd');
      expect(_ids(rankMediaSearchResults(items, 'F1')).first, 'f1');
      expect(_ids(rankMediaSearchResults(items, 'KBFC')).first, 'f1');
      expect(_ids(rankMediaSearchResults(items, 'CASWL')).first, 'changan');
      expect(_ids(rankMediaSearchResults(items, 'ZASWL')).first, 'changan');
      expect(_ids(rankMediaSearchResults(items, 'CQSL')).first, 'chongqing');
      expect(_ids(rankMediaSearchResults(items, 'ZQSL')).first, 'chongqing');
    });
  });
}

List<String> _ids(Iterable<MediaItem> items) => [for (final item in items) item.id];

MediaPerson _person(String id, String name) =>
    MediaPerson(id: id, name: name, backend: MediaBackend.plex, serverId: ServerId('plex-1'));

List<String> _hitIds(Iterable<SearchHit> hits) => [
  for (final hit in hits)
    switch (hit) {
      MediaSearchHit(:final item) => item.id,
      PersonSearchHit(:final person) => person.id,
    },
];

List<String> _fullyRankedIds(List<MediaItem> items, String query) => _ids(rankMediaSearchResults(items, query));
