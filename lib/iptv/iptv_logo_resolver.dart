import 'iptv_models.dart';

/// Resolves a channel logo without requiring every IPTV provider to publish
/// `tvg-logo` metadata. Providers commonly ship only a channel name, so fall
/// back to public logo libraries: the wide Fanmingming set for national and
/// provincial channels, then a tighter-cropped pack that also carries many
/// provincial sub-channels. Unknown local channels still get a readable
/// monogram fallback in the UI.
abstract final class IptvLogoResolver {
  static const String _logoBaseUrl = 'https://raw.githubusercontent.com/fanmingming/live/main/tv/';
  static const String _packBaseUrl = 'https://raw.githubusercontent.com/akiralereal/iptv/main/logo-pack/';

  static final RegExp _backupSuffix = RegExp(r'\s*(?:备用|线路|镜像|源)\s*\d+\s*$', caseSensitive: false);
  static final RegExp _qualitySuffix = RegExp(r'\s*(?:高清|超清|蓝光|HD|FHD|UHD)\s*$', caseSensitive: false);
  static final RegExp _cctvCETV = RegExp(r'^(CCTV|CETV)\s*[- ]?\s*(\d+)\s*(?:综合)?$', caseSensitive: false);
  static final RegExp _letterDigitSeparator = RegExp(r'([A-Za-z])\s*[- ]\s*(\d)');
  static final RegExp _spaces = RegExp(r'\s+');
  static final RegExp _numericId = RegExp(r'^\d+$');
  static final RegExp _cctvLogoName = RegExp(r'^CCTV(\d+\+?)$');
  static final RegExp _cetvLogoName = RegExp(r'^CETV(\d+)$');

  /// Names that differ between playlists and the logo libraries.
  static const Map<String, String> _aliases = {
    // CCTV's English channel became CGTN in 2016; playlists still ship the
    // old name and the libraries only carry the new one.
    'CCTVNEWS': 'CGTN',
  };

  /// Every logo URL worth trying for [channel], in order: the provider's own
  /// artwork first, then the wide library, then the supplementary pack. The
  /// caller tries them in order and only shows a monogram when all fail, so a
  /// channel the first library misses can still find artwork in the second.
  static List<String> candidates(IptvChannel channel) {
    final urls = <String>[];
    void add(String? url) {
      if (url == null || url.isEmpty || urls.contains(url)) return;
      urls.add(url);
    }

    final explicit = channel.logo?.trim();
    if (explicit != null && _isHttpUrl(explicit)) add(explicit);

    final names = _usableNames(channel);
    for (final name in names) {
      add('$_logoBaseUrl${Uri.encodeComponent(name)}.png');
    }
    for (final name in names) {
      add('$_packBaseUrl${Uri.encodeComponent(name)}.png');
    }
    return urls;
  }

  /// A compact, stable label for the logo placeholder and for channels whose
  /// artwork is unavailable.
  static String fallbackLabel(IptvChannel channel) {
    final normalized = normalize(channel.name);
    final cctv = _cctvLogoName.firstMatch(normalized);
    if (cctv != null) return 'C${cctv.group(1)}';
    final cetv = _cetvLogoName.firstMatch(normalized);
    if (cetv != null) return 'E${cetv.group(1)}';

    final source = channel.name.trim();
    if (source.isEmpty) return 'TV';
    return String.fromCharCodes(source.runes.take(2)).toUpperCase();
  }

  /// Normalizes provider names to the file names used by the public logo
  /// libraries, e.g. `CCTV-1 综合` -> `CCTV1`, `CCTV13 备用1` -> `CCTV13`.
  static String normalize(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    value = value.replaceFirst(_backupSuffix, '');
    value = value.replaceFirst(_qualitySuffix, '');

    final cctvCETV = _cctvCETV.firstMatch(value);
    if (cctvCETV != null) {
      return '${cctvCETV.group(1)!.toUpperCase()}${cctvCETV.group(2)}';
    }

    value = value.replaceAllMapped(_letterDigitSeparator, (match) => '${match.group(1)}${match.group(2)}');
    value = value.replaceAll(_spaces, '');
    if (value.length > 64) return '';
    final upper = value.toUpperCase();
    return _aliases[upper] ?? upper;
  }

  static List<String> _usableNames(IptvChannel channel) {
    final names = <String>[];
    for (final candidate in [channel.tvgName, channel.name, channel.tvgId]) {
      if (candidate == null) continue;
      final normalized = normalize(candidate);
      if (normalized.isEmpty) continue;
      // Numeric IDs identify the EPG channel, not its artwork.
      if (_numericId.hasMatch(normalized)) continue;
      if (!names.contains(normalized)) names.add(normalized);
    }
    return names;
  }

  static bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
  }
}
