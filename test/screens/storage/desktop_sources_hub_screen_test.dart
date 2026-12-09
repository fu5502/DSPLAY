import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/library/local_library_client.dart';
import 'package:dsplay/providers/multi_server_provider.dart';
import 'package:dsplay/screens/settings/add_connection_screen.dart';
import 'package:dsplay/screens/storage/desktop_sources_hub_screen.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/dsplay/dsplay_server_client.dart';
import 'package:dsplay/utils/platform_detector.dart';

import '../../test_helpers/backend_client_fixtures.dart';
import '../../test_helpers/multi_server_fixtures.dart';
import '../../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    TvDetectionService.debugSetAppleTVOverride(false);
    PlatformDetector.debugSetIsDesktopOSOverride(true);
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  Future<void> pumpHub(
    WidgetTester tester, {
    required Size physicalSize,
    required MultiServerProvider multiServer,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = physicalSize;
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final mounts = MountManager(MountRegistry(db));
    addTearDown(() async {
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<MultiServerProvider>.value(value: multiServer),
        ],
        child: TranslationProvider(
          child: InputModeTracker(
            child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const DesktopSourcesHubScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('defaults to mounts tab, filters built-in servers from count, and switches to AddConnectionScreen', (
    tester,
  ) async {
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.zh));
    addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

    final multi = testMultiServer(
      clients: [
        testJellyfinClient(connection: testJellyfinConnection(machineId: LocalLibraryClient.localServerId)),
        testJellyfinClient(connection: testJellyfinConnection(machineId: DSPLAYServerClient.primaryServerId)),
        testEmbyClient(
          connection: testEmbyConnection(machineId: 'ext-emby-1', serverName: 'External Emby'),
        ),
      ],
    );

    await pumpHub(tester, physicalSize: const Size(1280, 720), multiServer: multi.provider);

    // Tab 0 defaults: Mounts active, unmatched button visible, add mount primary CTA.
    expect(find.text('网盘 / 本地挂载'), findsOneWidget);
    expect(find.text('外部媒体服务器 (1)'), findsOneWidget);
    expect(find.text('未匹配文件'), findsOneWidget);
    expect(find.text(t.storage.addMount), findsAtLeastNWidgets(1));

    // Switch to Tab 1 (external media servers).
    await tester.tap(find.text('外部媒体服务器 (1)'));
    await tester.pumpAndSettle();

    expect(find.text('未匹配文件'), findsNothing);
    expect(find.text('添加服务器'), findsOneWidget);

    // Tapping 添加服务器 opens AddConnectionScreen.
    await tester.tap(find.text('添加服务器'));
    await tester.pumpAndSettle();

    expect(find.byType(AddConnectionScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('renders without overflow in narrow desktop/pad width (680x720)', (tester) async {
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.zh));
    addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

    final multi = testMultiServer(
      clients: [
        testJellyfinClient(connection: testJellyfinConnection(machineId: LocalLibraryClient.localServerId)),
        testEmbyClient(connection: testEmbyConnection(machineId: 'ext-emby-1')),
      ],
    );

    await pumpHub(tester, physicalSize: const Size(680, 720), multiServer: multi.provider);

    expect(tester.takeException(), isNull);
    expect(find.text('网盘 / 本地挂载'), findsOneWidget);
    expect(find.text('外部媒体服务器 (1)'), findsOneWidget);

    await tester.tap(find.text('外部媒体服务器 (1)'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('添加服务器'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
