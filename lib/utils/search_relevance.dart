import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:string_similarity/string_similarity.dart';
import 'package:unorm_dart/unorm_dart.dart';

import '../media/media_item.dart';
import '../media/media_person.dart';
import '../media/search_hit.dart';
import 'chinese_pinyin.dart';

const int defaultMediaSearchLimit = 100;

final RegExp _searchSeparatorPattern = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);

List<MediaItem> rankMediaSearchResults(List<MediaItem> items, String query, {int? limit}) =>
    _rankBySearchRelevance(items, query, _mediaScore, limit: limit);

List<MediaPerson> rankPeopleSearchResults(List<MediaPerson> people, String query, {int? limit}) =>
    _rankBySearchRelevance(people, query, _personScore, limit: limit);

/// Titles and people on one scale; see [_personNameWeight] for how the two
/// compare. Equal scores keep input order, so a caller that lists titles first
/// breaks ties toward titles.
List<SearchHit> rankSearchHits(List<SearchHit> hits, String query, {int? limit}) =>
    _rankBySearchRelevance(hits, query, _hitScore, limit: limit);

List<T> _rankBySearchRelevance<T>(
  List<T> items,
  String query,
  double Function(T item, _NormalizedSearchQuery query) scoreOf, {
  int? limit,
}) {
  if (limit != null) {
    RangeError.checkNotNegative(limit, 'limit');
    if (limit == 0) return const [];
  }
  if (items.isEmpty) return const [];

  final searchQuery = _NormalizedSearchQuery(query);
  if (searchQuery.text.isEmpty) {
    return limit == null ? List<T>.of(items) : items.take(limit).toList();
  }

  if (limit == null || limit >= items.length) {
    final ranked = <_Ranked<T>>[
      for (var i = 0; i < items.length; i++)
        _Ranked(item: items[i], score: scoreOf(items[i], searchQuery), originalIndex: i),
    ]..sort(_compareRankedBestFirst);
    return [for (final entry in ranked) entry.item];
  }

  final retained = HeapPriorityQueue<_Ranked<T>>(_compareRankedWorstFirst);
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final score = scoreOf(item, searchQuery);
    if (retained.length < limit) {
      retained.add(_Ranked(item: item, score: score, originalIndex: i));
      continue;
    }

    final worst = retained.first;
    if (score > worst.score || (score == worst.score && i < worst.originalIndex)) {
      retained
        ..removeFirst()
        ..add(_Ranked(item: item, score: score, originalIndex: i));
    }
  }

  final ranked = retained.toList()..sort(_compareRankedBestFirst);
  return [for (final entry in ranked) entry.item];
}

double _hitScore(SearchHit hit, _NormalizedSearchQuery query) => switch (hit) {
  MediaSearchHit(:final item) => _mediaScore(item, query),
  PersonSearchHit(:final person) => _personScore(person, query),
};

double _mediaScore(MediaItem item, _NormalizedSearchQuery query) {
  var best = query.score(item.title, 1.0);
  best = math.max(best, query.score(item.titleSort, 0.98));
  best = math.max(best, query.score(item.originalTitle, 0.96, shortQueryTokenPrefixOnly: true));
  best = math.max(best, query.score(item.grandparentTitle, 0.9));
  best = math.max(best, query.score(item.parentTitle, 0.8));
  return best;
}

/// Scores a single text field for search relevance on the 0–1000 scale.
double scoreTextForSearch(String query, String? candidate, {bool shortQueryTokenPrefixOnly = false}) {
  final normalizedQuery = _NormalizedSearchQuery(query);
  if (normalizedQuery.text.isEmpty) return 0;
  return normalizedQuery.score(candidate, 1.0, shortQueryTokenPrefixOnly: shortQueryTokenPrefixOnly);
}

/// Scores a local catalog record (title, original title, newline-separated aliases).
///
/// Short ASCII queries (`<= 3` chars) only match foreign/non-Chinese aliases and
/// original titles at token prefixes so substring coincidences like `Dete[kt]iv`
/// or `Ma[kt]ens` do not pollute Chinese initial searches like `KT`.
double scoreCatalogEntryForSearch(
  String query, {
  required String title,
  String? originalTitle,
  String? aliases,
}) {
  final normalizedQuery = _NormalizedSearchQuery(query);
  if (normalizedQuery.text.isEmpty) return 0;

  var best = normalizedQuery.score(title, 1.0, allowFuzzyOnly: false);
  best = math.max(
    best,
    normalizedQuery.score(originalTitle, 0.96, shortQueryTokenPrefixOnly: true, allowFuzzyOnly: false),
  );

  if (aliases != null && aliases.isNotEmpty) {
    for (final rawAlias in aliases.split('\n')) {
      final alias = rawAlias.trim();
      if (alias.isEmpty) continue;
      final isChineseAlias = containsChinese(alias);
      final weight = isChineseAlias
          ? 0.90
          : (normalizedQuery.compactText.length <= 3 ? 0.68 : 0.72);
      best = math.max(
        best,
        normalizedQuery.score(alias, weight, shortQueryTokenPrefixOnly: !isChineseAlias, allowFuzzyOnly: false),
      );
    }
  }
  return best;
}

/// A person's name scores 95% of a title's. Within one match class (prefix,
/// substring, tokens) the shorter candidate earns the higher closeness bonus,
/// and names are shorter than titles, so at full weight "Rick" ranked every
/// actor named Rick above *Rick and Morty*. At 0.95 a title beats a person in
/// the same class, while an exact name (950) still beats every partial title
/// match (a prefix peaks just under 950), and a name prefix still beats a
/// title that merely contains the query.
const double _personNameWeight = 0.95;

double _personScore(MediaPerson person, _NormalizedSearchQuery query) => query.score(person.name, _personNameWeight);

/// Produces an accent-sensitive search key where canonical/compatibility
/// equivalents and Unicode typography compare alike.
String normalizeSearchText(String? value) {
  if (value == null) return '';
  return nfkc(value).toLowerCase().replaceAll(_searchSeparatorPattern, ' ').trim();
}

double _scoreNormalizedField(
  _NormalizedSearchQuery query,
  String candidate, {
  required String rawCandidate,
  bool shortQueryTokenPrefixOnly = false,
  bool allowFuzzyOnly = true,
}) {
  final isChineseCandidate = containsChinese(rawCandidate);
  if (shortQueryTokenPrefixOnly && query.isAsciiAlnum && !isChineseCandidate && query.compactText.length <= 3) {
    if (candidate == query.text) return 1000;
    if (candidate.startsWith(query.text)) {
      return 900 + _lengthCloseness(query.text, candidate, 50);
    }
    final candidateTokens = _tokens(candidate);
    for (final token in candidateTokens) {
      if (token == query.text) return 780;
      if (token.startsWith(query.text)) return 740 + _lengthCloseness(query.text, token, 30);
    }
    return 0;
  }

  var baseScore = 0.0;
  if (candidate == query.text) {
    baseScore = 1000;
  } else if (candidate.startsWith(query.text)) {
    baseScore = 900 + _lengthCloseness(query.text, candidate, 50);
  } else if (candidate.contains(query.text)) {
    baseScore = 800 + _lengthCloseness(query.text, candidate, 50);
  } else {
    final queryTokens = query.tokens;
    final candidateTokens = _tokens(candidate);
    if (queryTokens.isNotEmpty && candidateTokens.isNotEmpty) {
      final candidateTokenSet = candidateTokens.toSet();
      final matchingTokens = queryTokens.where(candidateTokenSet.contains).length;
      final sortedCandidate = _sortedTokens(candidateTokens);
      final tokenSimilarity = StringSimilarity.compareTwoStrings(query.sortedTokens, sortedCandidate);
      final rawSimilarity = StringSimilarity.compareTwoStrings(query.text, candidate);
      final fuzzyScore = math.max(rawSimilarity, tokenSimilarity) * 650;

      if (matchingTokens == queryTokens.length) {
        baseScore = math.max(700 + tokenSimilarity * 100, fuzzyScore);
      } else if (matchingTokens > 0) {
        baseScore = math.max(400 + (matchingTokens / queryTokens.length) * 100, fuzzyScore);
      } else if (allowFuzzyOnly) {
        baseScore = fuzzyScore;
      }
    }
  }

  if (query.isAsciiAlnum && isChineseCandidate) {
    final pinyinMatch = matchPinyin(query.compactText, rawCandidate);
    if (pinyinMatch != null) {
      final pinyinScore = switch (pinyinMatch.kind) {
        PinyinMatchKind.initialsExact => 880.0,
        PinyinMatchKind.fullExact => 875.0,
        PinyinMatchKind.initialsPrefix =>
          820.0 + _lengthClosenessByLength(query.compactText.length, pinyinMatch.matchedKeyLength, 45),
        PinyinMatchKind.fullPrefix =>
          810.0 + _lengthClosenessByLength(query.compactText.length, pinyinMatch.matchedKeyLength, 35),
        PinyinMatchKind.initialsContains =>
          720.0 + _lengthClosenessByLength(query.compactText.length, pinyinMatch.matchedKeyLength, 40),
        PinyinMatchKind.fullContains =>
          700.0 + _lengthClosenessByLength(query.compactText.length, pinyinMatch.matchedKeyLength, 30),
      };
      if (pinyinScore > baseScore) return pinyinScore;
    }
  }

  return baseScore;
}

List<String> _tokens(String value) => value.split(' ').where((token) => token.isNotEmpty).toList();

String _sortedTokens(List<String> tokens) {
  final sorted = List<String>.of(tokens)..sort();
  return sorted.join(' ');
}

double _lengthCloseness(String query, String candidate, double maxBonus) =>
    _lengthClosenessByLength(query.length, candidate.length, maxBonus);

double _lengthClosenessByLength(int queryLength, int candidateLength, double maxBonus) {
  final longest = math.max(queryLength, candidateLength);
  if (longest == 0) return 0;
  final distance = (candidateLength - queryLength).abs();
  final closeness = math.max(0.0, math.min(1.0, 1 - distance / longest));
  return maxBonus * closeness;
}

int _compareRankedBestFirst<T>(_Ranked<T> a, _Ranked<T> b) {
  final scoreComparison = b.score.compareTo(a.score);
  if (scoreComparison != 0) return scoreComparison;
  return a.originalIndex.compareTo(b.originalIndex);
}

int _compareRankedWorstFirst<T>(_Ranked<T> a, _Ranked<T> b) {
  final scoreComparison = a.score.compareTo(b.score);
  if (scoreComparison != 0) return scoreComparison;
  return b.originalIndex.compareTo(a.originalIndex);
}

class _NormalizedSearchQuery {
  _NormalizedSearchQuery(String value) : text = normalizeSearchText(value);

  final String text;
  late final List<String> tokens = _tokens(text);
  late final String sortedTokens = _sortedTokens(tokens);
  late final bool isAsciiAlnum = isAsciiAlnumSearchQuery(text);
  late final String compactText = text.replaceAll(' ', '');

  /// Relevance of [value] to this query on the 0–1000 scale, times [weight].
  double score(
    String? value,
    double weight, {
    bool shortQueryTokenPrefixOnly = false,
    bool allowFuzzyOnly = true,
  }) {
    if (value == null) return 0;
    final candidate = normalizeSearchText(value);
    if (candidate.isEmpty) return 0;
    return _scoreNormalizedField(
          this,
          candidate,
          rawCandidate: value,
          shortQueryTokenPrefixOnly: shortQueryTokenPrefixOnly,
          allowFuzzyOnly: allowFuzzyOnly,
        ) *
        weight;
  }
}

class _Ranked<T> {
  const _Ranked({required this.item, required this.score, required this.originalIndex});

  final T item;
  final double score;
  final int originalIndex;
}
