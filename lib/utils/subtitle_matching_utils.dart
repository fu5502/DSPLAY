import 'package:path/path.dart' as p;

import 'codec_utils.dart';

/// Normalizes a subtitle URI or local filesystem path for stable equality checks.
///
/// Remote `http://` / `https://` URLs keep their exact casing so signed query
/// parameters are never altered; local filesystem paths and `file://` URIs are
/// unescaped, slash-normalized, and lowercased so Windows drive/path casing
/// differences never cause mismatches.
String normalizeSubtitleUriKey(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return trimmed;
  }
  if (lower.startsWith('file://')) {
    try {
      return Uri.parse(trimmed).toFilePath().replaceAll('\\', '/').toLowerCase();
    } catch (_) {
      var stripped = trimmed.substring('file://'.length);
      if (RegExp(r'^/[a-zA-Z]:').hasMatch(stripped)) {
        stripped = stripped.substring(1);
      }
      return stripped.replaceAll('\\', '/').toLowerCase();
    }
  }
  return trimmed.replaceAll('\\', '/').toLowerCase();
}

enum ChineseSubtitleStyle { unknown, simplified, traditional, bilingualSimplified, bilingualTraditional, bilingual }

bool isChineseSubtitleLanguage(String? language) {
  if (language == null) return false;
  final norm = language.trim().toLowerCase().replaceAll('_', '-');
  if (norm.isEmpty) return false;
  final base = norm.split('-').first;
  return base == 'zh' || base == 'zho' || base == 'chi' || base == 'cmn' || base == 'chs' || base == 'cht';
}

final RegExp _bilingualAsciiPattern = RegExp(
  r'(?:^|[^a-z])(bilingual|dual|chs[&_+\s-]?eng|cht[&_+\s-]?eng|sc[&_+\s-]?jp|tc[&_+\s-]?jp|jpsc|jptc)(?:[^a-z]|$)',
);
final RegExp _simplifiedAsciiPattern = RegExp(
  r'(?:^|[^a-z])(chs|sc|jpsc|gb|gbk|hans|zh-hans|zh_hans|zh-cn|zh_cn|zh-sg|zh_sg)(?:[^a-z]|$)',
);
final RegExp _traditionalAsciiPattern = RegExp(
  r'(?:^|[^a-z])(cht|tc|jptc|big5|hant|zh-hant|zh_hant|zh-tw|zh_tw|zh-hk|zh_hk)(?:[^a-z]|$)',
);

/// Classifies the script/bilingual style of a Chinese subtitle from its metadata
/// (and external filename when applicable).
ChineseSubtitleStyle classifyChineseSubtitleStyle({String? language, String? title, String? uri}) {
  final parts = <String>[
    if (language != null && language.trim().isNotEmpty) language.trim(),
    if (title != null && title.trim().isNotEmpty) title.trim(),
    if (uri != null && uri.trim().isNotEmpty) p.basename(uri.trim()),
  ];
  if (parts.isEmpty) return ChineseSubtitleStyle.unknown;
  final combined = parts.join(' ').toLowerCase();

  final isBilingual =
      combined.contains('双语') ||
      combined.contains('雙語') ||
      combined.contains('简英') ||
      combined.contains('简日') ||
      combined.contains('中英') ||
      combined.contains('中日') ||
      combined.contains('繁英') ||
      combined.contains('繁日') ||
      _bilingualAsciiPattern.hasMatch(combined);

  final isSimplified =
      combined.contains('简体') ||
      combined.contains('简中') ||
      combined.contains('简字') ||
      combined.contains('简英') ||
      combined.contains('简日') ||
      _simplifiedAsciiPattern.hasMatch(combined);

  final isTraditional =
      combined.contains('繁体') ||
      combined.contains('繁體') ||
      combined.contains('繁中') ||
      combined.contains('繁字') ||
      combined.contains('繁英') ||
      combined.contains('繁日') ||
      combined.contains('正体') ||
      combined.contains('正體') ||
      _traditionalAsciiPattern.hasMatch(combined);

  if (isSimplified && !isTraditional) {
    return isBilingual ? ChineseSubtitleStyle.bilingualSimplified : ChineseSubtitleStyle.simplified;
  }
  if (isTraditional && !isSimplified) {
    return isBilingual ? ChineseSubtitleStyle.bilingualTraditional : ChineseSubtitleStyle.traditional;
  }
  if (isBilingual) {
    return ChineseSubtitleStyle.bilingual;
  }
  return ChineseSubtitleStyle.unknown;
}

bool _isSimplifiedFamily(ChineseSubtitleStyle style) =>
    style == ChineseSubtitleStyle.simplified || style == ChineseSubtitleStyle.bilingualSimplified;

bool _isTraditionalFamily(ChineseSubtitleStyle style) =>
    style == ChineseSubtitleStyle.traditional || style == ChineseSubtitleStyle.bilingualTraditional;

bool _isBilingualStyle(ChineseSubtitleStyle style) =>
    style == ChineseSubtitleStyle.bilingual ||
    style == ChineseSubtitleStyle.bilingualSimplified ||
    style == ChineseSubtitleStyle.bilingualTraditional;

/// Scores how well [style] fits [preferred] (or default Simplified-first Chinese
/// ordering when [preferred] is null/unknown).
int chineseStylePreferenceScore(ChineseSubtitleStyle style, {ChineseSubtitleStyle? preferred}) {
  if (preferred != null && preferred != ChineseSubtitleStyle.unknown) {
    if (style == preferred) return 4;
    if ((_isSimplifiedFamily(preferred) && _isSimplifiedFamily(style)) ||
        (_isTraditionalFamily(preferred) && _isTraditionalFamily(style))) {
      return 2;
    }
    if (_isBilingualStyle(preferred) && _isBilingualStyle(style)) return 1;
    return 0;
  }

  return switch (style) {
    ChineseSubtitleStyle.bilingualSimplified => 5,
    ChineseSubtitleStyle.simplified => 4,
    ChineseSubtitleStyle.bilingual => 3,
    ChineseSubtitleStyle.bilingualTraditional => 2,
    ChineseSubtitleStyle.traditional => 1,
    ChineseSubtitleStyle.unknown => 0,
  };
}

/// Returns true when [codec] is a text-based subtitle format (preferred over
/// bitmap formats like PGS/VobSub during tie-breaking).
bool isTextSubtitleCodec(String? codec) {
  if (codec == null) return false;
  final norm = codec.trim().toLowerCase();
  if (norm.isEmpty) return false;
  if (CodecUtils.isTextSubtitleCodec(norm)) return true;
  if (CodecUtils.isImageSubtitleCodec(norm) || norm == 'xsub') return false;
  return switch (norm) {
    'tx3g' || 'text' || 'utf8' || 'smi' || 'sami' || 'lrc' || 'ttml' || 'dfxp' => true,
    _ => false,
  };
}
