import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/screens/storage/storage_browser_screen.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/utils/platform_detector.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/storage/storage_driver.dart';
import 'package:dsplay/storage/storage_mount.dart';
import 'package:dsplay/storage/storage_path.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/widgets/tv_remote_hint_bar.dart';

import '../../test_helpers/prefs.dart';

class _FakeBrowserDriver implements StorageDriver {
  @override
  StorageKind get kind => StorageKind.quark;

  @override
  Future<void> check() async {}

  @override
  Future<List<StorageEntry>> list(String path, {StorageEntry? parent}) async {
    if (path == StoragePath.root) {
      return [
        StorageEntry(
          path: '/Movies',
          name: 'Movies',
          isDirectory: true,
          modifiedAt: DateTime(2026, 5, 1, 10, 30),
        ),
        StorageEntry(
          path: '/Dune.2024.4K.HDR.mkv',
          name: 'Dune.2024.4K.HDR.mkv',
          isDirectory: false,
          size: 12 * 1024 * 1024 * 1024,
          modifiedAt: DateTime(2026, 6, 12, 20, 15),
        ),
        StorageEntry(
          path: '/readme.txt',
          name: 'readme.txt',
          isDirectory: false,
          size: 2048,
          modifiedAt: DateTime(2026, 4, 2, 9, 0),
        ),
      ];
    }
    if (path == '/Movies') {
      return [
        StorageEntry(
          path: '/Movies/Interstellar.2160p.DV.mkv',
          name: 'Interstellar.2160p.DV.mkv',
          isDirectory: false,
          size: 18 * 1024 * 1024 * 1024,
          modifiedAt: DateTime(2026, 6, 18, 22, 0),
        ),
      ];
    }
    return const [];
  }

  @override
  Future<StorageEntry> stat(String path) async => StorageEntry(path: path, name: path, isDirectory: true);

  @override
  Stream<List<int>> openRead(StorageEntry entry, {int start = 0, int? end}) => const Stream.empty();

  @override
  Future<void> close() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mount = StorageMount(
    id: 'm-quark',
    kind: StorageKind.quark,
    displayName: '夸克网盘测试',
  );

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.debugReset();
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.debugReset();
  });

  Future<MountManager> createMounts(WidgetTester tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(mount);
    final mounts = MountManager(
      registry,
      driverFactory: (m, {bool useFallback = false}) => _FakeBrowserDriver(),
    );
    addTearDown(() async {
      await mounts.dispose();
      await db.close();
    });
    return mounts;
  }

  Widget wrapApp(MountManager mounts, Widget home) {
    return Provider<MountManager>.value(
      value: mounts,
      child: InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
          home: home,
        ),
      ),
    );
  }

  testWidgets('Desktop mode renders detail table, filtering, sorting, grid toggle, and breadcrumbs', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await TvDetectionService.getInstance(forceTv: false);
    final mounts = await createMounts(tester);

    await tester.pumpWidget(
      wrapApp(mounts, const StorageBrowserScreen(mount: mount, path: StoragePath.root)),
    );
    await tester.pumpAndSettle();

    expect(find.text('夸克网盘测试'), findsWidgets);
    expect(find.text('1 个目录 · 2 个文件'), findsOneWidget);
    expect(find.text('名称'), findsOneWidget);
    expect(find.text('类型'), findsOneWidget);
    expect(find.text('大小'), findsOneWidget);
    expect(find.text('修改时间'), findsOneWidget);

    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('Dune.2024.4K.HDR.mkv'), findsOneWidget);
    expect(find.text('readme.txt'), findsOneWidget);
    expect(find.text('MKV'), findsOneWidget);
    expect(find.text('4K'), findsOneWidget);
    expect(find.text('HDR'), findsOneWidget);
    expect(find.byType(GridView), findsNothing);

    // Inline directory filter.
    await tester.enterText(find.byType(TextField), 'Dune');
    await tester.pumpAndSettle();
    expect(find.text('Dune.2024.4K.HDR.mkv'), findsOneWidget);
    expect(find.text('Movies'), findsNothing);
    expect(find.text('readme.txt'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('readme.txt'), findsOneWidget);

    // Media-only toggle hides readme.txt while preserving folder and video.
    await tester.tap(find.text('仅看影音'));
    await tester.pumpAndSettle();
    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('Dune.2024.4K.HDR.mkv'), findsOneWidget);
    expect(find.text('readme.txt'), findsNothing);

    await tester.tap(find.text('仅看影音'));
    await tester.pumpAndSettle();
    expect(find.text('readme.txt'), findsOneWidget);

    // Switch to grid mode cleanly.
    await tester.tap(find.text('网格'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);

    // Navigate into subfolder in-place and return via root breadcrumb.
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('Interstellar.2160p.DV.mkv'), findsOneWidget);
    expect(find.text('DV'), findsOneWidget);
    expect(find.text('4K'), findsOneWidget);
    expect(find.text('0 个目录 · 1 个文件'), findsOneWidget);

    await tester.tap(find.text('夸克网盘测试').last);
    await tester.pumpAndSettle();
    expect(find.text('readme.txt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV mode defaults to grid with hint bar, D-pad select enters folder, and Escape climbs up one level', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await TvDetectionService.getInstance(forceTv: true);
    final mounts = await createMounts(tester);

    await tester.pumpWidget(
      wrapApp(
        mounts,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StorageBrowserScreen(mount: mount, path: StoragePath.root),
                    ),
                  );
                },
                child: const Text('OpenBrowser'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('OpenBrowser'));
    await tester.pumpAndSettle();

    expect(find.byType(StorageBrowserScreen), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(TvRemoteHintBar), findsOneWidget);
    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('readme.txt'), findsOneWidget);

    // First autofocused grid card is Movies; D-pad select enters subfolder.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Interstellar.2160p.DV.mkv'), findsOneWidget);
    expect(find.byType(StorageBrowserScreen), findsOneWidget);

    // Back/Escape steps up one directory instead of popping the whole route.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StorageBrowserScreen), findsOneWidget);
    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('readme.txt'), findsOneWidget);

    // Switch TV view to list and back to grid with media-only toggle.
    await tester.tap(find.text('仅看影音'));
    await tester.pumpAndSettle();
    expect(find.text('readme.txt'), findsNothing);

    await tester.tap(find.text('列表'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsNothing);
    expect(find.text('名称'), findsOneWidget);

    await tester.tap(find.text('网格'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
