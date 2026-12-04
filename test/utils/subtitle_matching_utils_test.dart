import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/utils/subtitle_matching_utils.dart';

void main() {
  group('normalizeSubtitleUriKey', () {
    test('normalizes Windows paths and file:// URIs identically', () {
      expect(normalizeSubtitleUriKey(r'C:\Users\Test\Subs\Movie.zh.ASS'), 'c:/users/test/subs/movie.zh.ass');
      expect(normalizeSubtitleUriKey('file:///C:/Users/Test/Subs/Movie.zh.ASS'), 'c:/users/test/subs/movie.zh.ass');
      expect(normalizeSubtitleUriKey('  /var/mobile/Library/Subs/Sub.SRT  '), '/var/mobile/library/subs/sub.srt');
    });

    test('preserves exact casing of HTTP(S) URLs and query tokens', () {
      const signedUrl = 'https://example.com/Subs/Get?Token=AbCdEf123==&Fmt=ASS';
      expect(normalizeSubtitleUriKey('  $signedUrl  '), signedUrl);
    });
  });

  group('classifyChineseSubtitleStyle', () {
    test('classifies simplified, traditional, and bilingual markers accurately', () {
      expect(classifyChineseSubtitleStyle(language: 'zh-Hans', title: '简体中文'), ChineseSubtitleStyle.simplified);
      expect(
        classifyChineseSubtitleStyle(language: 'chi', title: 'CHS&ENG 双语特效'),
        ChineseSubtitleStyle.bilingualSimplified,
      );
      expect(classifyChineseSubtitleStyle(language: 'zh', title: 'SC_JP'), ChineseSubtitleStyle.bilingualSimplified);
      expect(classifyChineseSubtitleStyle(language: 'zh-Hant', title: '繁體中文'), ChineseSubtitleStyle.traditional);
      expect(
        classifyChineseSubtitleStyle(language: 'chi', title: 'CHT_ENG 雙語'),
        ChineseSubtitleStyle.bilingualTraditional,
      );
      expect(classifyChineseSubtitleStyle(language: 'zh', title: '中英双语'), ChineseSubtitleStyle.bilingual);
      expect(
        classifyChineseSubtitleStyle(language: 'zh', title: null, uri: '/subs/show.chs.ass'),
        ChineseSubtitleStyle.simplified,
      );
    });

    test('does not false-match ASCII tokens inside unrelated English/European titles', () {
      expect(classifyChineseSubtitleStyle(language: 'es', title: 'Spanish'), ChineseSubtitleStyle.unknown);
      expect(classifyChineseSubtitleStyle(language: 'en', title: 'Script Description'), ChineseSubtitleStyle.unknown);
      expect(classifyChineseSubtitleStyle(language: 'fr', title: 'French SDH'), ChineseSubtitleStyle.unknown);
    });
  });

  group('isTextSubtitleCodec', () {
    test('distinguishes text codecs from bitmap codecs', () {
      expect(isTextSubtitleCodec('ass'), isTrue);
      expect(isTextSubtitleCodec('SSA'), isTrue);
      expect(isTextSubtitleCodec('subrip'), isTrue);
      expect(isTextSubtitleCodec('srt'), isTrue);
      expect(isTextSubtitleCodec('webvtt'), isTrue);
      expect(isTextSubtitleCodec('pgs'), isFalse);
      expect(isTextSubtitleCodec('hdmv_pgs_subtitle'), isFalse);
      expect(isTextSubtitleCodec('vobsub'), isFalse);
      expect(isTextSubtitleCodec('dvd_subtitle'), isFalse);
      expect(isTextSubtitleCodec(null), isFalse);
    });
  });
}
