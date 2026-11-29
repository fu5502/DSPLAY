import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/exceptions/media_server_exceptions.dart';
import 'package:ttplay/providers/update_provider.dart';
import 'package:ttplay/services/desktop_update_platform.dart';

class _MockDesktopUpdateDriver implements DesktopUpdateDriver {
  @override
  bool isSupported = true;

  DesktopStartupConfirmResult confirmResult = const DesktopStartupConfirmResult();
  String? stagedVersion;
  String? stagedPackagePath;
  String? stagedPackageVersion;
  Object? stageError;
  bool restartResult = true;
  bool restartCalled = false;
  Future<void> Function()? capturedOnBeforeExit;

  @override
  Future<DesktopStartupConfirmResult> confirmRunningVersionAndCleanup(String currentVersion) async => confirmResult;

  @override
  Future<String?> findAlreadyStagedVersion() async => stagedVersion;

  @override
  DesktopUpdateAsset? selectAsset(List<dynamic>? rawAssets) {
    if (rawAssets == null || rawAssets.isEmpty) return null;
    for (final raw in rawAssets) {
      if (raw is Map && raw['name'] == 'ttplay-windows-x64-update.zip') {
        return DesktopUpdateAsset(
          name: raw['name'] as String,
          downloadUrl: raw['browser_download_url'] as String,
          size: raw['size'] as int?,
          sha256: raw['sha256'] as String?,
          arch: 'x64',
        );
      }
    }
    return null;
  }

  @override
  Future<void> stageDownloadedPackage({required String archivePath, required String version}) async {
    if (stageError != null) throw stageError!;
    stagedPackagePath = archivePath;
    stagedPackageVersion = version;
    stagedVersion = version;
  }

  @override
  Future<bool> restartToApplyUpdate({required Future<void> Function() onBeforeExit}) async {
    restartCalled = true;
    capturedOnBeforeExit = onBeforeExit;
    if (restartResult) {
      await onBeforeExit();
    }
    return restartResult;
  }
}

Map<String, dynamic> _releaseInfo({String version = '2.27.0', bool withZip = true}) => {
  'hasUpdate': true,
  'currentVersion': '2.26.26',
  'latestVersion': version,
  'releaseUrl': 'https://github.com/ttainet/TTPlay/releases/tag/$version',
  'releaseName': 'TTPlay $version',
  'releaseNotes': 'Changelog for $version',
  'publishedAt': '2026-11-29T00:00:00Z',
  'assets': [
    if (withZip)
      {
        'name': 'ttplay-windows-x64-update.zip',
        'browser_download_url': 'https://example.com/ttplay-windows-x64-update.zip',
        'size': 1024,
      },
  ],
};

void main() {
  test('startup silently downloads and stages update when autoCheck and autoDownload are enabled', () async {
    final driver = _MockDesktopUpdateDriver();
    final downloadCompleter = Completer<String>();
    var cleanupCalled = false;

    final provider = UpdateProvider(
      driver: driver,
      getCurrentVersion: () async => '2.26.26',
      cleanupCachedUpdates: () async {
        cleanupCalled = true;
      },
      checkOnStartup: () async => _releaseInfo(version: '2.27.0'),
      downloadDesktopUpdate: ({required asset, required version, onProgress, abort}) {
        onProgress?.call(512, 1024);
        return downloadCompleter.future;
      },
      requestGracefulExit: () async {},
    );
    addTearDown(provider.dispose);

    final fallbackDialog = await provider.initializeOnStartup(autoCheck: true, autoDownload: true);
    expect(fallbackDialog, isNull);
    expect(cleanupCalled, isTrue);
    expect(provider.phase, UpdatePhase.downloading);
    expect(provider.receivedBytes, 512);
    expect(provider.totalBytes, 1024);
    expect(provider.downloadProgress, 0.5);

    downloadCompleter.complete('/tmp/update.zip');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(provider.phase, UpdatePhase.readyToRestart);
    expect(provider.readyVersion, '2.27.0');
    expect(driver.stagedPackagePath, '/tmp/update.zip');
    expect(driver.stagedPackageVersion, '2.27.0');
  });

  test('startup restores already staged version without re-downloading', () async {
    final driver = _MockDesktopUpdateDriver()..stagedVersion = '2.27.0';
    var downloadCalled = false;

    final provider = UpdateProvider(
      driver: driver,
      getCurrentVersion: () async => '2.26.26',
      cleanupCachedUpdates: () async {},
      checkOnStartup: () async => _releaseInfo(version: '2.27.0'),
      downloadDesktopUpdate: ({required asset, required version, onProgress, abort}) async {
        downloadCalled = true;
        return '/tmp/unused.zip';
      },
      requestGracefulExit: () async {},
    );
    addTearDown(provider.dispose);

    final fallback = await provider.initializeOnStartup(autoCheck: true, autoDownload: true);
    expect(fallback, isNull);
    expect(downloadCalled, isFalse);
    expect(provider.phase, UpdatePhase.readyToRestart);
    expect(provider.readyVersion, '2.27.0');
  });

  test('startup skips auto-downloading a version that previously rolled back', () async {
    final driver = _MockDesktopUpdateDriver()
      ..confirmResult = const DesktopStartupConfirmResult(lastFailedVersion: '2.27.0');
    var downloadCalled = false;

    final provider = UpdateProvider(
      driver: driver,
      getCurrentVersion: () async => '2.26.26',
      cleanupCachedUpdates: () async {},
      checkOnStartup: () async => _releaseInfo(version: '2.27.0'),
      downloadDesktopUpdate: ({required asset, required version, onProgress, abort}) async {
        downloadCalled = true;
        return '/tmp/unused.zip';
      },
      requestGracefulExit: () async {},
    );
    addTearDown(provider.dispose);

    final fallback = await provider.initializeOnStartup(autoCheck: true, autoDownload: true);
    expect(fallback, isNull);
    expect(downloadCalled, isFalse);
    expect(provider.lastRolledBackVersion, '2.27.0');
    expect(provider.phase, UpdatePhase.available);
  });

  test('manual check, cancel download, retry, and restartToApplyUpdate transitions', () async {
    final driver = _MockDesktopUpdateDriver();
    var exitRequested = false;
    var attempt = 0;
    Completer<String>? firstDownload;

    final provider = UpdateProvider(
      driver: driver,
      getCurrentVersion: () async => '2.26.26',
      cleanupCachedUpdates: () async {},
      checkOnStartup: () async => null,
      checkManually: () async => _releaseInfo(version: '2.27.0'),
      downloadDesktopUpdate: ({required asset, required version, onProgress, abort}) {
        attempt++;
        if (attempt == 1) {
          firstDownload = Completer<String>();
          unawaited(
            abort?.trigger.whenComplete(() {
              if (!firstDownload!.isCompleted) {
                firstDownload!.completeError(
                  MediaServerHttpException(type: MediaServerHttpErrorType.cancelled, message: 'cancelled'),
                );
              }
            }),
          );
          return firstDownload!.future;
        }
        if (attempt == 2) {
          return Future.error(StateError('network glitch'));
        }
        return Future.value('/tmp/retry.zip');
      },
      requestGracefulExit: () async {
        exitRequested = true;
      },
    );
    addTearDown(provider.dispose);

    final hasUpdate = await provider.checkForUpdatesManually(autoDownload: false);
    expect(hasUpdate, isTrue);
    expect(provider.phase, UpdatePhase.available);

    final dl1 = provider.startBackgroundDownload();
    expect(provider.phase, UpdatePhase.downloading);
    provider.cancelDownload();
    await dl1;
    expect(provider.phase, UpdatePhase.available);

    // Failed download enters error phase with message
    await provider.startBackgroundDownload();
    expect(provider.phase, UpdatePhase.error);
    expect(provider.errorMessage, contains('network glitch'));

    // Retry succeeds and enters readyToRestart
    await provider.startBackgroundDownload();
    expect(provider.phase, UpdatePhase.readyToRestart);
    expect(provider.readyVersion, '2.27.0');

    final restarted = await provider.restartToApplyUpdate();
    expect(restarted, isTrue);
    expect(driver.restartCalled, isTrue);
    expect(exitRequested, isTrue);
  });

  test('non-launcher platform (Android/TV) records available update and clears on skip', () async {
    final driver = _MockDesktopUpdateDriver()..isSupported = false;
    var cleanupCalled = false;

    final provider = UpdateProvider(
      driver: driver,
      isPlatformSupportedOverride: true,
      cleanupCachedUpdates: () async {
        cleanupCalled = true;
      },
      checkOnStartup: () async => _releaseInfo(version: '2.28.0', withZip: false),
    );
    addTearDown(provider.dispose);

    final fallback = await provider.initializeOnStartup(autoCheck: true, autoDownload: true);
    expect(cleanupCalled, isTrue);
    expect(fallback?['latestVersion'], '2.28.0');
    expect(provider.phase, UpdatePhase.available);
    expect(provider.hasVisibleUpdateEntry, isTrue);
    expect(provider.availableVersion, '2.28.0');

    provider.markVersionSkipped('2.28.0');
    expect(provider.phase, UpdatePhase.idle);
    expect(provider.hasVisibleUpdateEntry, isFalse);
  });

  test('iOS platform override suppresses in-app update entries', () async {
    final driver = _MockDesktopUpdateDriver()..isSupported = false;
    var checkCalled = false;

    final provider = UpdateProvider(
      driver: driver,
      isPlatformSupportedOverride: false,
      checkOnStartup: () async {
        checkCalled = true;
        return _releaseInfo(version: '2.28.0', withZip: false);
      },
    );
    addTearDown(provider.dispose);

    final fallback = await provider.initializeOnStartup(autoCheck: true, autoDownload: true);
    expect(fallback, isNull);
    expect(checkCalled, isFalse);
    expect(provider.isInAppUpdateEntrySupported, isFalse);
    expect(provider.hasVisibleUpdateEntry, isFalse);

    provider.recordDiscoveredUpdate(_releaseInfo(version: '2.28.0', withZip: false));
    expect(provider.hasVisibleUpdateEntry, isFalse);
  });
}
