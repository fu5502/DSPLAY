import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import '../utils/app_logger.dart';
import '../utils/app_version.dart';
import '../utils/platform_detector.dart';

/// Desktop release archive metadata selected for the current OS and architecture.
class DesktopUpdateAsset {
  final String name;
  final String downloadUrl;
  final int? size;
  final String? sha256;
  final String arch;

  const DesktopUpdateAsset({required this.name, required this.downloadUrl, this.size, this.sha256, required this.arch});
}

/// Persistent version state read by the Windows native launcher (`current.json`).
class LauncherManifest {
  static const String fileName = 'current.json';

  final int schemaVersion;
  final String? active;
  final String? appVersion;
  final String? pending;
  final String? previous;
  final int pendingAttempts;
  final String? lastFailedVersion;

  const LauncherManifest({
    this.schemaVersion = 1,
    this.active,
    this.appVersion,
    this.pending,
    this.previous,
    this.pendingAttempts = 0,
    this.lastFailedVersion,
  });

  factory LauncherManifest.fromJson(Map<String, dynamic> json) {
    final rawSchema = json['schemaVersion'];
    final rawAttempts = json['pendingAttempts'];
    return LauncherManifest(
      schemaVersion: rawSchema is num ? rawSchema.toInt() : 1,
      active: _nonEmptyString(json['active']),
      appVersion: _nonEmptyString(json['appVersion']),
      pending: _nonEmptyString(json['pending']),
      previous: _nonEmptyString(json['previous']),
      pendingAttempts: rawAttempts is num ? rawAttempts.toInt() : 0,
      lastFailedVersion: _nonEmptyString(json['lastFailedVersion']),
    );
  }

  static String? _nonEmptyString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'active': active,
    'appVersion': appVersion,
    'pending': pending,
    'previous': previous,
    'pendingAttempts': pendingAttempts,
    'lastFailedVersion': lastFailedVersion,
  };

  LauncherManifest copyWith({
    int? schemaVersion,
    Object? active = _sentinel,
    Object? appVersion = _sentinel,
    Object? pending = _sentinel,
    Object? previous = _sentinel,
    int? pendingAttempts,
    Object? lastFailedVersion = _sentinel,
  }) {
    return LauncherManifest(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      active: identical(active, _sentinel) ? this.active : active as String?,
      appVersion: identical(appVersion, _sentinel) ? this.appVersion : appVersion as String?,
      pending: identical(pending, _sentinel) ? this.pending : pending as String?,
      previous: identical(previous, _sentinel) ? this.previous : previous as String?,
      pendingAttempts: pendingAttempts ?? this.pendingAttempts,
      lastFailedVersion: identical(lastFailedVersion, _sentinel)
          ? this.lastFailedVersion
          : lastFailedVersion as String?,
    );
  }

  static const Object _sentinel = Object();

  static Future<LauncherManifest?> readFrom(Directory installRoot) async {
    final file = File(path.join(installRoot.path, fileName));
    if (!await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return LauncherManifest.fromJson(decoded);
    } catch (error, stackTrace) {
      appLogger.w('Failed to parse launcher manifest', error: error, stackTrace: stackTrace);
      return null;
    }
  }

  Future<void> writeAtomically(Directory installRoot) async {
    final targetPath = path.join(installRoot.path, fileName);
    final tmpPath = path.join(installRoot.path, '$fileName.tmp.$pid');
    final tmpFile = File(tmpPath);
    final encoded = const JsonEncoder.withIndent('  ').convert(toJson());
    await tmpFile.writeAsString(encoded, flush: true);

    try {
      await tmpFile.rename(targetPath);
    } catch (_) {
      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmpFile.rename(targetPath);
    }
  }
}

/// Helpers for inspecting the Windows launcher installation layout.
class WindowsLauncherLayout {
  static final RegExp _validVersionTokenPattern = RegExp(r'^[0-9A-Za-z._+-]+$');

  static bool isValidVersionToken(String version) {
    if (version.isEmpty || version.contains('..')) return false;
    return _validVersionTokenPattern.hasMatch(version);
  }

  static bool _hasLauncherRootMarker(Directory dir) {
    return File(path.join(dir.path, 'ttplay.exe')).existsSync() ||
        File(path.join(dir.path, LauncherManifest.fileName)).existsSync() ||
        File(path.join(dir.path, 'unins000.exe')).existsSync() ||
        File(path.join(dir.path, '.winget')).existsSync();
  }

  /// Resolve the launcher install root when running inside `app/`, `app-<version>/`,
  /// or via `TTPLAY_INSTALL_ROOT`. Returns `null` for legacy flat installs.
  static Directory? resolveInstallRoot({String? executablePath, Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    final envRoot = env['TTPLAY_INSTALL_ROOT']?.trim();
    if (envRoot != null && envRoot.isNotEmpty) {
      final dir = Directory(envRoot);
      if (dir.existsSync()) return dir;
    }

    final exePath = executablePath ?? Platform.resolvedExecutable;
    if (exePath.isEmpty) return null;
    final exeDir = File(exePath).parent;
    final dirName = path.basename(exeDir.path);
    final isLegacyVersionedDir = dirName.startsWith('app-') && dirName.length > 4;
    final isFixedAppDir = dirName == 'app';
    if (isLegacyVersionedDir || isFixedAppDir) {
      final candidateRoot = exeDir.parent;
      if (candidateRoot.existsSync() && (isLegacyVersionedDir || _hasLauncherRootMarker(candidateRoot))) {
        return candidateRoot;
      }
    }
    return null;
  }

  /// True when `.winget` marker exists beside the executable or in the install root.
  static bool isWingetInstall({String? executablePath, Map<String, String>? environment}) {
    final exePath = executablePath ?? Platform.resolvedExecutable;
    if (exePath.isEmpty) return false;
    final exeDir = File(exePath).parent;
    if (File(path.join(exeDir.path, '.winget')).existsSync()) {
      return true;
    }
    final root = resolveInstallRoot(executablePath: exePath, environment: environment);
    if (root != null && File(path.join(root.path, '.winget')).existsSync()) {
      return true;
    }
    return false;
  }

  /// True when Inno Setup's `unins000.exe` exists beside the executable or in the install root.
  static bool isInstalledApp({String? executablePath, Map<String, String>? environment}) {
    final exePath = executablePath ?? Platform.resolvedExecutable;
    if (exePath.isEmpty) return false;
    final exeDir = File(exePath).parent;
    if (File(path.join(exeDir.path, 'unins000.exe')).existsSync()) {
      return true;
    }
    final root = resolveInstallRoot(executablePath: exePath, environment: environment);
    if (root != null && File(path.join(root.path, 'unins000.exe')).existsSync()) {
      return true;
    }
    return false;
  }

  static bool isDirectoryWritable(Directory dir) {
    if (!dir.existsSync()) return false;
    final probe = File(path.join(dir.path, '.ttplay-write-probe-$pid.tmp'));
    try {
      probe.writeAsStringSync('', flush: true);
      probe.deleteSync();
      return true;
    } catch (_) {
      try {
        if (probe.existsSync()) probe.deleteSync();
      } catch (_) {}
      return false;
    }
  }

  static String detectWindowsArch({String? platformVersion, Map<String, String>? environment}) {
    final versionText = (platformVersion ?? Platform.version).toLowerCase();
    if (versionText.contains('arm64') || versionText.contains('aarch64')) {
      return 'arm64';
    }
    final env = environment ?? Platform.environment;
    final archEnv = (env['PROCESSOR_ARCHITEW6432'] ?? env['PROCESSOR_ARCHITECTURE'] ?? '').toUpperCase();
    if (archEnv.contains('ARM64')) {
      return 'arm64';
    }
    return 'x64';
  }
}

class DesktopStartupConfirmResult {
  final bool promotedFromPending;
  final String? lastFailedVersion;
  final int cleanedCount;

  const DesktopStartupConfirmResult({this.promotedFromPending = false, this.lastFailedVersion, this.cleanedCount = 0});
}

abstract class DesktopUpdateDriver {
  bool get isSupported;

  DesktopUpdateAsset? selectAsset(List<dynamic>? rawAssets);

  Future<DesktopStartupConfirmResult> confirmRunningVersionAndCleanup(String currentVersion);

  Future<String?> findAlreadyStagedVersion();

  Future<void> stageDownloadedPackage({required String archivePath, required String version});

  Future<bool> restartToApplyUpdate({required Future<void> Function() onBeforeExit});
}

typedef DetachedProcessStarter =
    Future<Process> Function(String executable, List<String> arguments, {String? workingDirectory});

class WindowsLauncherUpdateDriver implements DesktopUpdateDriver {
  static const List<String> defaultRequiredBundleFiles = [
    'ttplay.exe',
    'flutter_windows.dll',
    'ttplay_stream.dll',
    'libmpv-2.dll',
    'data/app.so',
  ];

  static final RegExp _sha256DigestPattern = RegExp(r'^sha256:([0-9a-fA-F]{64})$');

  final Directory? installRootOverride;
  final String? archOverride;
  final DetachedProcessStarter? processStarterOverride;
  final int? currentPidOverride;
  final String? executablePathOverride;
  final List<String> requiredBundleFiles;
  final bool? isPackagedOverride;
  final bool? isWingetOverride;
  final Map<String, String>? environmentOverride;

  WindowsLauncherUpdateDriver({
    this.installRootOverride,
    this.archOverride,
    this.processStarterOverride,
    this.currentPidOverride,
    this.executablePathOverride,
    this.requiredBundleFiles = defaultRequiredBundleFiles,
    this.isPackagedOverride,
    this.isWingetOverride,
    this.environmentOverride,
  });

  Directory? get _installRoot => installRootOverride ?? WindowsLauncherLayout.resolveInstallRoot();

  String get _arch => archOverride ?? WindowsLauncherLayout.detectWindowsArch();

  @override
  bool get isSupported {
    if (!Platform.isWindows && installRootOverride == null) return false;
    final isPackaged = isPackagedOverride ?? PlatformDetector.isPackagedInstall();
    if (isPackaged) return false;
    final isWinget = isWingetOverride ?? WindowsLauncherLayout.isWingetInstall();
    if (isWinget) return false;
    final root = _installRoot;
    if (root == null || !root.existsSync()) return false;
    if (!File(path.join(root.path, 'ttplay.exe')).existsSync()) return false;
    return WindowsLauncherLayout.isDirectoryWritable(root);
  }

  @override
  DesktopUpdateAsset? selectAsset(List<dynamic>? rawAssets) {
    if (rawAssets == null || rawAssets.isEmpty) return null;
    final arch = _arch.toLowerCase();
    final expectedName = 'ttplay-windows-$arch-update.zip';

    for (final raw in rawAssets) {
      if (raw is! Map) continue;
      final name = (raw['name'] as String?)?.trim() ?? '';
      if (name.toLowerCase() != expectedName) continue;

      final url = (raw['browser_download_url'] as String?)?.trim() ?? '';
      final parsedUri = Uri.tryParse(url);
      if (parsedUri == null || parsedUri.scheme.toLowerCase() != 'https') continue;

      final rawSize = raw['size'];
      final size = rawSize is num ? rawSize.toInt() : null;
      final sha256 = _parseSha256Digest(raw['digest']);

      return DesktopUpdateAsset(name: name, downloadUrl: url, size: size, sha256: sha256, arch: arch);
    }

    return null;
  }

  static String? _parseSha256Digest(Object? raw) {
    if (raw is! String) return null;
    final match = _sha256DigestPattern.firstMatch(raw.trim());
    return match?.group(1)?.toLowerCase();
  }

  bool _hasValidBundle(Directory appDir) {
    for (final relPath in requiredBundleFiles) {
      final normalized = path.joinAll([appDir.path, ...relPath.split('/')]);
      if (!File(normalized).existsSync()) return false;
    }
    return true;
  }

  @override
  Future<DesktopStartupConfirmResult> confirmRunningVersionAndCleanup(String currentVersion) async {
    final root = _installRoot;
    if (root == null || !WindowsLauncherLayout.isValidVersionToken(currentVersion)) {
      return const DesktopStartupConfirmResult();
    }

    final exePath = executablePathOverride ?? Platform.resolvedExecutable;
    final exeDir = exePath.isEmpty ? null : File(exePath).parent;
    final exeDirName = exeDir == null ? '' : path.basename(exeDir.path);
    final inRoot = exeDir != null && path.equals(path.canonicalize(exeDir.parent.path), path.canonicalize(root.path));
    final fixedAppExe = File(path.join(root.path, 'app', 'ttplay.exe'));
    final runningInFixedApp = inRoot && exeDirName == 'app';
    final runningInLegacyCurrent = inRoot && exeDirName == 'app-$currentVersion';
    final useFixedAppLayout = runningInFixedApp || (!runningInLegacyCurrent && fixedAppExe.existsSync());

    final env = environmentOverride ?? Platform.environment;
    final swapDeferred = env['TTPLAY_UPDATE_SWAP_DEFERRED']?.trim();
    if (swapDeferred != null && swapDeferred.isNotEmpty) {
      appLogger.w('Windows launcher deferred update swap ($swapDeferred); running $currentVersion');
    }

    var manifest = await LauncherManifest.readFrom(root) ?? const LauncherManifest();
    var promoted = false;

    if (manifest.pending == currentVersion ||
        manifest.active != currentVersion ||
        (useFixedAppLayout && manifest.appVersion != currentVersion)) {
      final previousActive = manifest.active;
      promoted = manifest.pending == currentVersion;
      final existingPending = manifest.pending;
      final keepExistingPending =
          !promoted &&
          existingPending != null &&
          WindowsLauncherLayout.isValidVersionToken(existingPending) &&
          isNewerVersion(existingPending, currentVersion) &&
          _hasValidBundle(Directory(path.join(root.path, 'app-$existingPending')));
      manifest = manifest.copyWith(
        active: currentVersion,
        appVersion: useFixedAppLayout ? currentVersion : manifest.appVersion,
        previous: (previousActive != null && previousActive != currentVersion) ? previousActive : manifest.previous,
        pending: keepExistingPending ? existingPending : null,
        pendingAttempts: keepExistingPending ? manifest.pendingAttempts : 0,
      );
      await manifest.writeAtomically(root);
    }

    final keepDirs = <String>{if (!useFixedAppLayout) 'app-$currentVersion'};
    final pendingVer = manifest.pending;
    if (pendingVer != null &&
        WindowsLauncherLayout.isValidVersionToken(pendingVer) &&
        _hasValidBundle(Directory(path.join(root.path, 'app-$pendingVer')))) {
      keepDirs.add('app-$pendingVer');
    }

    var cleanedCount = 0;
    try {
      await for (final entity in root.list(followLinks: false)) {
        final name = path.basename(entity.path);
        if (entity is Directory) {
          if (name == 'app') continue;
          final isAppDir = name.startsWith('app-') && !keepDirs.contains(name);
          final isStagingDir = name.startsWith('.staging-');
          final isFailedDir = name.startsWith('.failed-');
          final isBackupDir = name.startsWith('.backup-app');
          if (!isAppDir && !isStagingDir && !isFailedDir && !isBackupDir) continue;
          try {
            await entity.delete(recursive: true);
            cleanedCount++;
          } catch (error) {
            appLogger.w('Failed to remove obsolete directory $name', error: error);
          }
        } else if (entity is File) {
          if (!name.startsWith('ttplay.exe.old.') && !name.startsWith('ttplay.exe.new.')) continue;
          try {
            await entity.delete();
            cleanedCount++;
          } catch (error) {
            appLogger.w('Failed to remove obsolete launcher temp file $name', error: error);
          }
        }
      }
    } catch (error, stackTrace) {
      appLogger.w('Failed to scan install root for cleanup', error: error, stackTrace: stackTrace);
    }

    await _refreshOuterLauncherIfBundled(root, inRoot ? exeDir : null);

    return DesktopStartupConfirmResult(
      promotedFromPending: promoted,
      lastFailedVersion: manifest.lastFailedVersion,
      cleanedCount: cleanedCount,
    );
  }

  Future<void> _refreshOuterLauncherIfBundled(Directory root, Directory? exeDirInRoot) async {
    try {
      final candidate = exeDirInRoot != null
          ? File(path.join(exeDirInRoot.path, 'ttplay_launcher.exe'))
          : File(path.join(root.path, 'app', 'ttplay_launcher.exe'));
      if (!await candidate.exists()) return;
      if (await candidate.length() <= 0) return;

      final outerLauncher = File(path.join(root.path, 'ttplay.exe'));
      if (!await outerLauncher.exists()) return;

      final bundledDigest = (await sha256.bind(candidate.openRead()).first).toString();
      final outerDigest = (await sha256.bind(outerLauncher.openRead()).first).toString();
      if (bundledDigest == outerDigest) return;

      final suffix = currentPidOverride ?? pid;
      final newFile = File(path.join(root.path, 'ttplay.exe.new.$suffix'));
      final oldFile = File(path.join(root.path, 'ttplay.exe.old.$suffix'));
      if (await newFile.exists()) await newFile.delete();
      if (await oldFile.exists()) await oldFile.delete();

      await candidate.copy(newFile.path);
      await outerLauncher.rename(oldFile.path);
      try {
        await newFile.rename(outerLauncher.path);
      } catch (_) {
        if (await oldFile.exists()) {
          await oldFile.rename(outerLauncher.path);
        }
        rethrow;
      }
      try {
        if (await oldFile.exists()) await oldFile.delete();
      } catch (_) {}
    } catch (error, stackTrace) {
      appLogger.w('Failed to refresh outer Windows launcher', error: error, stackTrace: stackTrace);
    }
  }

  @override
  Future<String?> findAlreadyStagedVersion() async {
    final root = _installRoot;
    if (root == null) return null;
    final manifest = await LauncherManifest.readFrom(root);
    final pending = manifest?.pending;
    if (pending == null || !WindowsLauncherLayout.isValidVersionToken(pending)) {
      return null;
    }
    final pendingDir = Directory(path.join(root.path, 'app-$pending'));
    if (!await pendingDir.exists() || !_hasValidBundle(pendingDir)) {
      return null;
    }
    return pending;
  }

  @override
  Future<void> stageDownloadedPackage({required String archivePath, required String version}) async {
    final root = _installRoot;
    if (root == null) {
      throw StateError('Launcher install root not available');
    }
    if (!WindowsLauncherLayout.isValidVersionToken(version)) {
      throw ArgumentError.value(version, 'version', 'Invalid version token');
    }

    final manifest = await LauncherManifest.readFrom(root) ?? const LauncherManifest();
    if (manifest.active == version) {
      throw StateError('Cannot stage version $version because it is currently active');
    }

    final stagingDir = Directory(path.join(root.path, '.staging-$version'));
    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }
    await stagingDir.create(recursive: true);

    try {
      await Isolate.run(() => _extractZipStrictly(archivePath, stagingDir.path));

      if (!_hasValidBundle(stagingDir)) {
        throw StateError('Extracted update package is missing required application files');
      }

      final targetAppDir = Directory(path.join(root.path, 'app-$version'));
      if (await targetAppDir.exists()) {
        await targetAppDir.delete(recursive: true);
      }

      await stagingDir.rename(targetAppDir.path);

      final updatedManifest = manifest.copyWith(pending: version, pendingAttempts: 0);
      await updatedManifest.writeAtomically(root);
    } catch (error) {
      try {
        if (await stagingDir.exists()) {
          await stagingDir.delete(recursive: true);
        }
      } catch (_) {}
      rethrow;
    }

    try {
      final archiveFile = File(archivePath);
      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }
    } catch (_) {}
  }

  static void _extractZipStrictly(String archivePath, String stagingPath) {
    final canonicalStaging = path.canonicalize(stagingPath);
    final input = InputFileStream(archivePath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      for (final entry in archive) {
        final rawName = entry.name.replaceAll('\\', '/');
        if (rawName.isEmpty || rawName == '.' || rawName == './') continue;
        if (entry.isSymbolicLink) {
          throw StateError('Refusing symbolic link entry in update archive: $rawName');
        }
        final resolvedOut = path.normalize(path.join(canonicalStaging, rawName));
        final canonicalOut = path.canonicalize(resolvedOut);
        if (!path.isWithin(canonicalStaging, canonicalOut)) {
          throw StateError('Refusing archive path outside staging directory: $rawName');
        }
        if (entry.isDirectory) {
          Directory(canonicalOut).createSync(recursive: true);
          continue;
        }
        Directory(path.dirname(canonicalOut)).createSync(recursive: true);
        final output = OutputFileStream(canonicalOut);
        try {
          entry.writeContent(output);
        } finally {
          output.closeSync();
        }
      }
    } finally {
      input.closeSync();
    }
  }

  @override
  Future<bool> restartToApplyUpdate({required Future<void> Function() onBeforeExit}) async {
    final root = _installRoot;
    if (root == null) return false;
    final launcherExe = File(path.join(root.path, 'ttplay.exe'));
    if (!await launcherExe.exists()) return false;
    final staged = await findAlreadyStagedVersion();
    if (staged == null) return false;

    final waitPid = currentPidOverride ?? pid;
    final args = ['--ttplay-wait-pid=$waitPid'];

    final starter =
        processStarterOverride ??
        (executable, arguments, {workingDirectory}) =>
            Process.start(executable, arguments, workingDirectory: workingDirectory, mode: ProcessStartMode.detached);

    await starter(launcherExe.path, args, workingDirectory: root.path);
    await onBeforeExit();
    return true;
  }
}

class UnsupportedDesktopUpdateDriver implements DesktopUpdateDriver {
  @override
  bool get isSupported => false;

  @override
  DesktopUpdateAsset? selectAsset(List<dynamic>? rawAssets) => null;

  @override
  Future<DesktopStartupConfirmResult> confirmRunningVersionAndCleanup(String currentVersion) async =>
      const DesktopStartupConfirmResult();

  @override
  Future<String?> findAlreadyStagedVersion() async => null;

  @override
  Future<void> stageDownloadedPackage({required String archivePath, required String version}) {
    throw UnsupportedError('Desktop background updates are not supported on this platform');
  }

  @override
  Future<bool> restartToApplyUpdate({required Future<void> Function() onBeforeExit}) async => false;
}

DesktopUpdateDriver createDefaultDesktopUpdateDriver() {
  if (Platform.isWindows) {
    return WindowsLauncherUpdateDriver();
  }
  return UnsupportedDesktopUpdateDriver();
}
