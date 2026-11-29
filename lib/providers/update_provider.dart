import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../exceptions/media_server_exceptions.dart';
import '../services/app_exit_service.dart';
import '../services/desktop_update_platform.dart';
import '../services/update_service.dart';
import '../utils/app_logger.dart';
import '../utils/media_server_http_client.dart';

enum UpdatePhase { idle, checking, available, downloading, extracting, readyToRestart, restarting, error }

typedef DesktopDownloadFn =
    Future<String> Function({
      required DesktopUpdateAsset asset,
      required String version,
      void Function(int receivedBytes, int? totalBytes)? onProgress,
      AbortController? abort,
    });

/// Application-wide update controller that manages background desktop downloads,
/// archive pre-extraction, and restart-to-apply flows.
class UpdateProvider extends ChangeNotifier {
  final DesktopUpdateDriver _driver;
  final Future<Map<String, dynamic>?> Function() _checkOnStartup;
  final Future<Map<String, dynamic>?> Function() _checkManually;
  final DesktopDownloadFn _downloadDesktopUpdate;
  final Future<String> Function() _getCurrentVersion;
  final Future<void> Function() _cleanupCachedUpdates;
  final Future<void> Function() _requestGracefulExit;
  final bool? isPlatformSupportedOverride;

  UpdatePhase _phase = UpdatePhase.idle;
  Map<String, dynamic>? _updateInfo;
  DesktopUpdateAsset? _desktopAsset;
  String? _readyVersion;
  int _receivedBytes = 0;
  int? _totalBytes;
  String? _errorMessage;
  String? _lastRolledBackVersion;
  AbortController? _abortController;
  bool _disposed = false;
  DateTime? _lastProgressNotifyAt;

  UpdateProvider({
    DesktopUpdateDriver? driver,
    Future<Map<String, dynamic>?> Function()? checkOnStartup,
    Future<Map<String, dynamic>?> Function()? checkManually,
    DesktopDownloadFn? downloadDesktopUpdate,
    Future<String> Function()? getCurrentVersion,
    Future<void> Function()? cleanupCachedUpdates,
    Future<void> Function()? requestGracefulExit,
    this.isPlatformSupportedOverride,
  }) : _driver = driver ?? createDefaultDesktopUpdateDriver(),
       _checkOnStartup = checkOnStartup ?? UpdateService.checkForUpdatesOnStartup,
       _checkManually = checkManually ?? UpdateService.checkForUpdates,
       _downloadDesktopUpdate =
           downloadDesktopUpdate ??
           (({required asset, required version, onProgress, abort}) => UpdateService.downloadDesktopUpdate(
             asset: asset,
             version: version,
             onProgress: onProgress,
             abort: abort,
           )),
       _getCurrentVersion =
           getCurrentVersion ??
           (() async {
             final info = await PackageInfo.fromPlatform();
             return info.version;
           }),
       _cleanupCachedUpdates = cleanupCachedUpdates ?? UpdateService.cleanupCachedUpdates,
       _requestGracefulExit = requestGracefulExit ?? (() => AppExitService.requestGracefulExit());

  UpdatePhase get phase => _phase;
  Map<String, dynamic>? get updateInfo => _updateInfo;
  DesktopUpdateAsset? get desktopAsset => _desktopAsset;
  String? get readyVersion => _readyVersion;
  int get receivedBytes => _receivedBytes;
  int? get totalBytes => _totalBytes;
  String? get errorMessage => _errorMessage;
  String? get lastRolledBackVersion => _lastRolledBackVersion;

  /// Whether in-app update indicators & actions apply on this platform.
  /// Excludes iOS (App Store handled separately) and native Sparkle/WinSparkle builds.
  bool get isInAppUpdateEntrySupported =>
      (isPlatformSupportedOverride ?? !Platform.isIOS) &&
      UpdateService.isUpdateCheckAvailable &&
      !UpdateService.useNativeUpdater;

  bool get isDesktopBackgroundUpdateSupported => isInAppUpdateEntrySupported && _driver.isSupported;

  String? get availableVersion => _readyVersion ?? (_updateInfo?['latestVersion'] as String?);

  bool get hasVisibleUpdateEntry {
    if (!isInAppUpdateEntrySupported) return false;
    return switch (_phase) {
      UpdatePhase.available ||
      UpdatePhase.downloading ||
      UpdatePhase.extracting ||
      UpdatePhase.readyToRestart ||
      UpdatePhase.restarting => true,
      UpdatePhase.error => _updateInfo != null,
      UpdatePhase.idle || UpdatePhase.checking => false,
    };
  }

  double? get downloadProgress {
    final total = _totalBytes;
    if (total == null || total <= 0) return null;
    return (_receivedBytes / total).clamp(0.0, 1.0);
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Record an update discovered via manual check on non-background platforms
  /// (e.g. Android or non-launcher Desktop) so toolbar & menu badges stay in sync.
  void recordDiscoveredUpdate(Map<String, dynamic> info) {
    if (_disposed || info['hasUpdate'] != true) return;
    _updateInfo = info;
    _phase = UpdatePhase.available;
    _errorMessage = null;
    _safeNotify();
  }

  /// Clear update badges when the user explicitly skips [version].
  void markVersionSkipped(String version) {
    if (_disposed) return;
    if (availableVersion != version) return;
    if (_phase == UpdatePhase.downloading || _phase == UpdatePhase.extracting || _phase == UpdatePhase.restarting) {
      return;
    }
    _updateInfo = null;
    _desktopAsset = null;
    _readyVersion = null;
    _errorMessage = null;
    _phase = UpdatePhase.idle;
    _safeNotify();
  }

  /// Confirm the running version on startup, clean old directories/caches,
  /// restore any already-staged pending version, and optionally check/download
  /// updates in the background.
  ///
  /// Returns update metadata ONLY when the caller should fall back to showing
  /// the legacy modal update dialog (e.g. Android or release without a zip).
  Future<Map<String, dynamic>?> initializeOnStartup({required bool autoCheck, required bool autoDownload}) async {
    if (_disposed || !isInAppUpdateEntrySupported) return null;

    if (isDesktopBackgroundUpdateSupported) {
      try {
        final currentVersion = await _getCurrentVersion();
        final confirm = await _driver.confirmRunningVersionAndCleanup(currentVersion);
        _lastRolledBackVersion = confirm.lastFailedVersion;
        if (confirm.lastFailedVersion != null) {
          appLogger.w('Previous update attempt to ${confirm.lastFailedVersion} rolled back by launcher');
        }
        await _cleanupCachedUpdates();

        final staged = await _driver.findAlreadyStagedVersion();
        if (staged != null && UpdateService.isNewerVersion(staged, currentVersion)) {
          _readyVersion = staged;
          _phase = UpdatePhase.readyToRestart;
          _safeNotify();
        }
      } catch (error, stackTrace) {
        appLogger.w('Desktop startup update reconciliation failed', error: error, stackTrace: stackTrace);
      }
    } else {
      await _cleanupCachedUpdates();
    }

    if (!autoCheck || _disposed) return null;

    final info = await _checkOnStartup();
    if (_disposed || info == null || info['hasUpdate'] != true) return null;

    if (!isDesktopBackgroundUpdateSupported) {
      _updateInfo = info;
      _phase = UpdatePhase.available;
      _safeNotify();
      return info;
    }

    final latestVersion = info['latestVersion'] as String;
    final asset = _driver.selectAsset(info['assets'] as List<dynamic>?);
    _updateInfo = info;
    _desktopAsset = asset;

    if (_readyVersion == latestVersion) {
      _phase = UpdatePhase.readyToRestart;
      _safeNotify();
      return null;
    }

    if (asset == null) {
      _phase = UpdatePhase.available;
      _safeNotify();
      return info;
    }

    if (autoDownload && latestVersion != _lastRolledBackVersion) {
      unawaited(startBackgroundDownload());
      return null;
    }

    _phase = UpdatePhase.available;
    _safeNotify();
    return null;
  }

  /// Manually check for updates. Returns `true` when an update is available.
  Future<bool> checkForUpdatesManually({required bool autoDownload}) async {
    if (_disposed) return false;
    if (_phase == UpdatePhase.checking ||
        _phase == UpdatePhase.downloading ||
        _phase == UpdatePhase.extracting ||
        _phase == UpdatePhase.restarting) {
      return _updateInfo != null;
    }

    _phase = UpdatePhase.checking;
    _errorMessage = null;
    _safeNotify();

    Map<String, dynamic>? info;
    try {
      info = await _checkManually();
    } catch (_) {
      _phase = _readyVersion != null ? UpdatePhase.readyToRestart : UpdatePhase.idle;
      _safeNotify();
      rethrow;
    }

    if (_disposed) return false;
    if (info == null || info['hasUpdate'] != true) {
      _phase = _readyVersion != null ? UpdatePhase.readyToRestart : UpdatePhase.idle;
      _safeNotify();
      return false;
    }

    _updateInfo = info;
    if (isDesktopBackgroundUpdateSupported) {
      final latestVersion = info['latestVersion'] as String;
      final asset = _driver.selectAsset(info['assets'] as List<dynamic>?);
      _desktopAsset = asset;

      if (_readyVersion == latestVersion) {
        _phase = UpdatePhase.readyToRestart;
        _safeNotify();
        return true;
      }

      if (asset != null) {
        if (autoDownload) {
          unawaited(startBackgroundDownload());
        } else {
          _phase = UpdatePhase.available;
          _safeNotify();
        }
        return true;
      }
    }

    _phase = UpdatePhase.available;
    _safeNotify();
    return true;
  }

  /// Download and pre-extract the selected desktop archive in the background.
  Future<void> startBackgroundDownload() async {
    if (_disposed) return;
    if (_phase == UpdatePhase.downloading || _phase == UpdatePhase.extracting || _phase == UpdatePhase.restarting) {
      return;
    }

    final asset = _desktopAsset;
    final info = _updateInfo;
    if (asset == null || info == null) return;

    final latestVersion = info['latestVersion'] as String;
    if (_readyVersion == latestVersion) {
      _phase = UpdatePhase.readyToRestart;
      _safeNotify();
      return;
    }

    final abort = AbortController();
    _abortController = abort;
    _phase = UpdatePhase.downloading;
    _receivedBytes = 0;
    _totalBytes = (asset.size != null && asset.size! > 0) ? asset.size : null;
    _errorMessage = null;
    _lastProgressNotifyAt = null;
    _safeNotify();

    try {
      final archivePath = await _downloadDesktopUpdate(
        asset: asset,
        version: latestVersion,
        abort: abort,
        onProgress: (received, total) {
          if (_disposed || abort.isAborted) return;
          _receivedBytes = received;
          if (total != null && total > 0) {
            _totalBytes = total;
          }
          final now = DateTime.now();
          final shouldNotify =
              _lastProgressNotifyAt == null ||
              now.difference(_lastProgressNotifyAt!) >= const Duration(milliseconds: 80) ||
              (total != null && total > 0 && received >= total);
          if (shouldNotify) {
            _lastProgressNotifyAt = now;
            _safeNotify();
          }
        },
      );
      if (_disposed) return;
      _abortController = null;

      _phase = UpdatePhase.extracting;
      _safeNotify();

      await _driver.stageDownloadedPackage(archivePath: archivePath, version: latestVersion);
      if (_disposed) return;

      _readyVersion = latestVersion;
      _phase = UpdatePhase.readyToRestart;
      _errorMessage = null;
      _safeNotify();
    } on MediaServerHttpException catch (error) {
      _abortController = null;
      if (_disposed) return;
      if (error.isCancellation || abort.isAborted) {
        _phase = _readyVersion != null ? UpdatePhase.readyToRestart : UpdatePhase.available;
        _errorMessage = null;
      } else {
        _phase = UpdatePhase.error;
        _errorMessage = error.message.isNotEmpty ? error.message : error.toString();
      }
      _safeNotify();
    } catch (error, stackTrace) {
      _abortController = null;
      if (_disposed) return;
      if (abort.isAborted) {
        _phase = _readyVersion != null ? UpdatePhase.readyToRestart : UpdatePhase.available;
        _errorMessage = null;
      } else {
        appLogger.e('Background desktop update failed', error: error, stackTrace: stackTrace);
        _phase = UpdatePhase.error;
        _errorMessage = error.toString();
      }
      _safeNotify();
    }
  }

  void cancelDownload() {
    _abortController?.abort();
  }

  /// Launch the native launcher with `--ttplay-wait-pid` and exit gracefully
  /// so the newly staged version starts immediately.
  Future<bool> restartToApplyUpdate() async {
    if (_disposed || _phase != UpdatePhase.readyToRestart) return false;
    _phase = UpdatePhase.restarting;
    _errorMessage = null;
    _safeNotify();

    try {
      final launched = await _driver.restartToApplyUpdate(onBeforeExit: _requestGracefulExit);
      if (!launched && !_disposed) {
        _phase = UpdatePhase.readyToRestart;
        _safeNotify();
      }
      return launched;
    } catch (error, stackTrace) {
      appLogger.e('Failed to restart to apply update', error: error, stackTrace: stackTrace);
      if (!_disposed) {
        _phase = UpdatePhase.readyToRestart;
        _errorMessage = error.toString();
        _safeNotify();
      }
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _abortController?.abort();
    super.dispose();
  }
}
