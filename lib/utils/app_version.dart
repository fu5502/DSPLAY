import 'package:package_info_plus/package_info_plus.dart';

import 'app_logger.dart';

/// Build-time application version injected via `--dart-define=APP_VERSION=...`.
const String compileTimeAppVersion = String.fromEnvironment('APP_VERSION');

/// Normalizes a version string by trimming whitespace, removing a single
/// leading `v`/`V` prefix, and dropping any `+build` suffix.
String normalizeAppVersion(String raw) {
  var value = raw.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.substring(1);
  }
  final plusIndex = value.indexOf('+');
  if (plusIndex >= 0) {
    value = value.substring(0, plusIndex);
  }
  return value.trim();
}

/// Resolves the running app version, preferring the compile-time `APP_VERSION`
/// define baked into `app.so` and falling back to [PackageInfo.fromPlatform].
Future<String> resolveCurrentAppVersion({
  String? compileTimeVersionOverride,
  Future<PackageInfo> Function()? packageInfoLoader,
}) async {
  final baked = normalizeAppVersion(compileTimeVersionOverride ?? compileTimeAppVersion);
  if (baked.isNotEmpty) {
    return baked;
  }
  final info = await (packageInfoLoader ?? PackageInfo.fromPlatform)();
  return normalizeAppVersion(info.version);
}

/// Parses a semantic version string into integer segments, stripping `+build`
/// and `-prerelease` suffixes on each segment.
List<int> parseVersionParts(String version) {
  return version.split('.').map((p) {
    final numPart = p.split('+').first.split('-').first;
    return int.tryParse(numPart) ?? 0;
  }).toList();
}

/// Returns true when [newVersion] is strictly newer than [currentVersion].
bool isNewerVersion(String newVersion, String currentVersion) {
  try {
    final newParts = parseVersionParts(newVersion);
    final currentParts = parseVersionParts(currentVersion);

    final maxLength = newParts.length > currentParts.length ? newParts.length : currentParts.length;

    for (int i = 0; i < maxLength; i++) {
      final newPart = i < newParts.length ? newParts[i] : 0;
      final currentPart = i < currentParts.length ? currentParts[i] : 0;

      if (newPart > currentPart) return true;
      if (newPart < currentPart) return false;
    }

    return false;
  } catch (error, stackTrace) {
    appLogger.e('Error comparing versions', error: error, stackTrace: stackTrace);
    return false;
  }
}
