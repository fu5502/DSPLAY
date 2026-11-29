import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ttplay/services/desktop_update_platform.dart';

class _FakeProcess implements Process {
  @override
  Future<int> get exitCode => Future.value(0);

  @override
  int get pid => 99999;

  @override
  IOSink get stdin => throw UnimplementedError();

  @override
  Stream<List<int>> get stdout => const Stream.empty();

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
}

File _createZipArchive(Directory dir, String fileName, Map<String, List<int>> entries) {
  final archive = Archive();
  for (final entry in entries.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  final zipBytes = ZipEncoder().encode(archive);
  final outFile = File(path.join(dir.path, fileName));
  outFile.writeAsBytesSync(zipBytes, flush: true);
  return outFile;
}

void main() {
  group('WindowsLauncherLayout', () {
    test('resolves install root from TTPLAY_INSTALL_ROOT when directory exists', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_root_env_');
      addTearDown(() => root.delete(recursive: true));

      final resolved = WindowsLauncherLayout.resolveInstallRoot(
        executablePath: path.join('C:', 'Other', 'ttplay.exe'),
        environment: {'TTPLAY_INSTALL_ROOT': root.path},
      );
      expect(resolved?.path, root.path);
    });

    test('resolves install root from app-<version> parent directory', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_root_dir_');
      addTearDown(() => root.delete(recursive: true));
      final appDir = Directory(path.join(root.path, 'app-2.26.26'))..createSync();

      final resolved = WindowsLauncherLayout.resolveInstallRoot(
        executablePath: path.join(appDir.path, 'ttplay.exe'),
        environment: const {},
      );
      expect(resolved?.path, root.path);
    });

    test('returns null for legacy flat executable path', () async {
      final flat = await Directory.systemTemp.createTemp('ttplay_flat_');
      addTearDown(() => flat.delete(recursive: true));

      final resolved = WindowsLauncherLayout.resolveInstallRoot(
        executablePath: path.join(flat.path, 'ttplay.exe'),
        environment: const {},
      );
      expect(resolved, isNull);
    });

    test('detects .winget and unins000.exe markers in install root from app-<ver>', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_markers_');
      addTearDown(() => root.delete(recursive: true));
      final appDir = Directory(path.join(root.path, 'app-2.26.26'))..createSync();
      final exePath = path.join(appDir.path, 'ttplay.exe');

      expect(WindowsLauncherLayout.isWingetInstall(executablePath: exePath, environment: const {}), isFalse);
      expect(WindowsLauncherLayout.isInstalledApp(executablePath: exePath, environment: const {}), isFalse);

      File(path.join(root.path, '.winget')).writeAsStringSync('');
      File(path.join(root.path, 'unins000.exe')).writeAsStringSync('');

      expect(WindowsLauncherLayout.isWingetInstall(executablePath: exePath, environment: const {}), isTrue);
      expect(WindowsLauncherLayout.isInstalledApp(executablePath: exePath, environment: const {}), isTrue);
    });

    test('detectWindowsArch distinguishes arm64 and x64', () {
      expect(
        WindowsLauncherLayout.detectWindowsArch(
          platformVersion: '3.13.1 (stable) on "windows_x64"',
          environment: {'PROCESSOR_ARCHITECTURE': 'AMD64'},
        ),
        'x64',
      );
      expect(
        WindowsLauncherLayout.detectWindowsArch(
          platformVersion: '3.13.1 (stable) on "windows_arm64"',
          environment: {'PROCESSOR_ARCHITECTURE': 'ARM64'},
        ),
        'arm64',
      );
      expect(
        WindowsLauncherLayout.detectWindowsArch(
          platformVersion: '3.13.1 (stable) on "windows_x64"',
          environment: {'PROCESSOR_ARCHITECTURE': 'x86', 'PROCESSOR_ARCHITEW6432': 'ARM64'},
        ),
        'arm64',
      );
    });
  });

  group('WindowsLauncherUpdateDriver', () {
    test('selectAsset chooses matching arch update zip over https', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_driver_select_');
      addTearDown(() => root.delete(recursive: true));
      final driver = WindowsLauncherUpdateDriver(installRootOverride: root, archOverride: 'x64');

      final rawAssets = [
        {
          'name': 'ttplay-windows-x64-portable.7z',
          'browser_download_url': 'https://example.com/portable.7z',
          'size': 100,
        },
        {
          'name': 'ttplay-windows-arm64-update.zip',
          'browser_download_url': 'https://example.com/arm64.zip',
          'size': 200,
        },
        {
          'name': 'ttplay-windows-x64-update.zip',
          'browser_download_url': 'http://insecure.example.com/x64.zip',
          'size': 250,
        },
        {
          'name': 'ttplay-windows-x64-update.zip',
          'browser_download_url':
              'https://github.com/ttainet/TTPlay/releases/download/2.27.0/ttplay-windows-x64-update.zip',
          'size': 300,
          'digest': 'sha256:${'a' * 64}',
        },
      ];

      final asset = driver.selectAsset(rawAssets);
      expect(asset, isNotNull);
      expect(asset!.name, 'ttplay-windows-x64-update.zip');
      expect(asset.arch, 'x64');
      expect(asset.size, 300);
      expect(asset.sha256, 'a' * 64);
    });

    test('stageDownloadedPackage extracts zip into app-<ver> and sets pending in current.json', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_driver_stage_');
      addTearDown(() => root.delete(recursive: true));
      final downloadDir = await Directory.systemTemp.createTemp('ttplay_zip_src_');
      addTearDown(() => downloadDir.delete(recursive: true));

      File(path.join(root.path, 'ttplay.exe')).writeAsStringSync('launcher');
      await const LauncherManifest(active: '2.26.26').writeAtomically(root);

      final zipFile = _createZipArchive(downloadDir, 'update.zip', {
        'ttplay.exe': utf8.encode('core-2.27.0'),
        'flutter_windows.dll': utf8.encode('dll'),
        'ttplay_stream.dll': utf8.encode('stream'),
        'libmpv-2.dll': utf8.encode('mpv'),
        'data/app.so': utf8.encode('app-so'),
      });

      final driver = WindowsLauncherUpdateDriver(
        installRootOverride: root,
        archOverride: 'x64',
        isPackagedOverride: false,
        isWingetOverride: false,
      );
      expect(driver.isSupported, isTrue);

      await driver.stageDownloadedPackage(archivePath: zipFile.path, version: '2.27.0');

      expect(File(path.join(root.path, 'app-2.27.0', 'ttplay.exe')).readAsStringSync(), 'core-2.27.0');
      expect(File(path.join(root.path, 'app-2.27.0', 'data', 'app.so')).readAsStringSync(), 'app-so');
      expect(Directory(path.join(root.path, '.staging-2.27.0')).existsSync(), isFalse);
      expect(zipFile.existsSync(), isFalse);

      final manifest = await LauncherManifest.readFrom(root);
      expect(manifest?.active, '2.26.26');
      expect(manifest?.pending, '2.27.0');
      expect(manifest?.pendingAttempts, 0);
      expect(await driver.findAlreadyStagedVersion(), '2.27.0');
    });

    test('stageDownloadedPackage rejects zip slip traversal and cleans staging directory', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_driver_zipslip_');
      addTearDown(() => root.delete(recursive: true));
      final downloadDir = await Directory.systemTemp.createTemp('ttplay_zipslip_src_');
      addTearDown(() => downloadDir.delete(recursive: true));

      await const LauncherManifest(active: '2.26.26').writeAtomically(root);
      final maliciousZip = _createZipArchive(downloadDir, 'evil.zip', {
        '../outside.txt': utf8.encode('pwned'),
        'ttplay.exe': utf8.encode('core'),
      });

      final driver = WindowsLauncherUpdateDriver(installRootOverride: root, archOverride: 'x64');
      await expectLater(
        driver.stageDownloadedPackage(archivePath: maliciousZip.path, version: '2.27.0'),
        throwsStateError,
      );

      expect(File(path.join(root.path, 'outside.txt')).existsSync(), isFalse);
      expect(Directory(path.join(root.path, '.staging-2.27.0')).existsSync(), isFalse);
      expect(Directory(path.join(root.path, 'app-2.27.0')).existsSync(), isFalse);
    });

    test('stageDownloadedPackage rejects incomplete bundle missing required files', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_driver_incomplete_');
      addTearDown(() => root.delete(recursive: true));
      final downloadDir = await Directory.systemTemp.createTemp('ttplay_incomplete_src_');
      addTearDown(() => downloadDir.delete(recursive: true));

      await const LauncherManifest(active: '2.26.26').writeAtomically(root);
      final incompleteZip = _createZipArchive(downloadDir, 'partial.zip', {'ttplay.exe': utf8.encode('core')});

      final driver = WindowsLauncherUpdateDriver(installRootOverride: root, archOverride: 'x64');
      await expectLater(
        driver.stageDownloadedPackage(archivePath: incompleteZip.path, version: '2.27.0'),
        throwsStateError,
      );

      expect(Directory(path.join(root.path, '.staging-2.27.0')).existsSync(), isFalse);
      expect(Directory(path.join(root.path, 'app-2.27.0')).existsSync(), isFalse);
    });

    test('confirmRunningVersionAndCleanup promotes pending, preserves active, and deletes old dirs', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_driver_confirm_');
      addTearDown(() => root.delete(recursive: true));

      Directory(path.join(root.path, 'app-2.25.0')).createSync();
      Directory(path.join(root.path, 'app-2.26.26')).createSync();
      Directory(path.join(root.path, 'app-2.27.0')).createSync();
      Directory(path.join(root.path, '.staging-2.27.0')).createSync();

      await const LauncherManifest(
        active: '2.26.26',
        pending: '2.27.0',
        pendingAttempts: 1,
        lastFailedVersion: '2.26.99',
      ).writeAtomically(root);

      final driver = WindowsLauncherUpdateDriver(installRootOverride: root, archOverride: 'x64');
      final result = await driver.confirmRunningVersionAndCleanup('2.27.0');

      expect(result.promotedFromPending, isTrue);
      expect(result.lastFailedVersion, '2.26.99');
      expect(result.cleanedCount, 3);
      expect(Directory(path.join(root.path, 'app-2.27.0')).existsSync(), isTrue);
      expect(Directory(path.join(root.path, 'app-2.26.26')).existsSync(), isFalse);
      expect(Directory(path.join(root.path, 'app-2.25.0')).existsSync(), isFalse);
      expect(Directory(path.join(root.path, '.staging-2.27.0')).existsSync(), isFalse);

      final manifest = await LauncherManifest.readFrom(root);
      expect(manifest?.active, '2.27.0');
      expect(manifest?.previous, '2.26.26');
      expect(manifest?.pending, isNull);
      expect(manifest?.pendingAttempts, 0);
    });

    test('restartToApplyUpdate launches native launcher with --ttplay-wait-pid and runs exit hook', () async {
      final root = await Directory.systemTemp.createTemp('ttplay_driver_restart_');
      addTearDown(() => root.delete(recursive: true));

      final launcherExe = File(path.join(root.path, 'ttplay.exe'))..writeAsStringSync('launcher');
      final pendingDir = Directory(path.join(root.path, 'app-2.27.0', 'data'))..createSync(recursive: true);
      File(path.join(root.path, 'app-2.27.0', 'ttplay.exe')).writeAsStringSync('core');
      File(path.join(root.path, 'app-2.27.0', 'flutter_windows.dll')).writeAsStringSync('dll');
      File(path.join(root.path, 'app-2.27.0', 'ttplay_stream.dll')).writeAsStringSync('stream');
      File(path.join(root.path, 'app-2.27.0', 'libmpv-2.dll')).writeAsStringSync('mpv');
      File(path.join(pendingDir.path, 'app.so')).writeAsStringSync('so');
      await const LauncherManifest(active: '2.26.26', pending: '2.27.0').writeAtomically(root);

      String? spawnedExe;
      List<String>? spawnedArgs;
      var exitHookCalled = false;

      final driver = WindowsLauncherUpdateDriver(
        installRootOverride: root,
        archOverride: 'x64',
        currentPidOverride: 4321,
        processStarterOverride: (exe, args) async {
          spawnedExe = exe;
          spawnedArgs = args;
          return _FakeProcess();
        },
      );

      final launched = await driver.restartToApplyUpdate(
        onBeforeExit: () async {
          exitHookCalled = true;
        },
      );

      expect(launched, isTrue);
      expect(spawnedExe, launcherExe.path);
      expect(spawnedArgs, ['--ttplay-wait-pid=4321']);
      expect(exitHookCalled, isTrue);
    });
  });
}
