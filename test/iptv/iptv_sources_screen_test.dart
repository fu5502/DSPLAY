import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/iptv/iptv_models.dart';
import 'package:dsplay/iptv/iptv_provider.dart';
import 'package:dsplay/screens/iptv/iptv_sources_screen.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/session/app_session_controller.dart';
import 'package:dsplay/session/app_session_models.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/utils/platform_detector.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const sampleM3u = '''
#EXTM3U
#EXTINF:-1 group-title="央视",CCTV1综合
https://live.example.com/cctv1.m3u8
''';

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    TvDetectionService.debugSetAppleTVOverride(false);
    TvDetectionService.setForceTVSync(false);
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.setForceTVSync(false);
  });

  test('IptvProvider keeps local sources visible and isolates member sources and favorites', () async {
    final provider = IptvProvider();
    addTearDown(provider.dispose);

    const localSrc = IptvSource(id: 'local:1', name: 'Local IPTV', m3uUrl: 'http://127.0.0.1:1001/a.m3u');
    const cloudSrc = IptvSource(
      id: 'cloud:c1',
      name: 'Cloud IPTV',
      m3uUrl: 'http://10.0.0.1:1001/c.m3u',
      isCloud: true,
      cloudSourceId: 'c1',
    );
    await provider.addLocalSource(localSrc);
    provider.setCloudSources([cloudSrc]);

    const chLocal = IptvChannel(
      id: 'ch_l',
      sourceId: 'local:1',
      name: 'CCTV1',
      group: '央视',
      variants: [IptvStreamVariant(url: 'https://live.example.com/1.m3u8', sourceId: 'local:1')],
    );
    const chCloud = IptvChannel(
      id: 'ch_c',
      sourceId: 'cloud:c1',
      name: 'CCTV5',
      group: '体育',
      variants: [IptvStreamVariant(url: 'https://live.example.com/5.m3u8', sourceId: 'cloud:c1')],
    );

    // Offline scope: sees only local sources & stores offline favorites.
    expect(provider.isCloudMode, isFalse);
    expect(provider.sources.map((s) => s.id), ['local:1']);
    await provider.toggleFavorite(chLocal);
    expect(provider.isFavorite(chLocal), isTrue);

    // Switch to Self-Hosted account A: local source and offline favorites are hidden.
    await provider.setSessionScope(isSelfHosted: true, accountScopeKey: 'acct_a');
    expect(provider.isCloudMode, isTrue);
    expect(provider.sources.map((s) => s.id), ['local:1', 'cloud:c1']);
    expect(provider.isFavorite(chLocal), isFalse);
    await provider.toggleFavorite(chCloud);
    expect(provider.isFavorite(chCloud), isTrue);

    // Switch to Self-Hosted account B: account A's favorites are isolated.
    await provider.setSessionScope(isSelfHosted: true, accountScopeKey: 'acct_b');
    expect(provider.isFavorite(chCloud), isFalse);

    // Back to Offline: local source and offline favorite return unchanged.
    await provider.setSessionScope(isSelfHosted: false);
    expect(provider.sources.map((s) => s.id), ['local:1']);
    expect(provider.isFavorite(chLocal), isTrue);
    expect(provider.isFavorite(chCloud), isFalse);
  });

  testWidgets('Signed-in TV can edit the same subscription list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    TvDetectionService.setForceTVSync(true);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final mounts = MountManager(MountRegistry(db));
    final sessionController = AppSessionController(db: db, mountManager: mounts);
    final session = SelfHostedSession(
      serverUrl: 'http://127.0.0.1:20001',
      username: 'alice',
      accessToken: 'tok',

      accountId: 'm1',
    );
    sessionController.debugSetStateForTesting(mode: AppLoginMode.selfHosted, selfHostedSession: session);

    final iptvProvider = IptvProvider();
    try {
      await iptvProvider.setSessionScope(isSelfHosted: true, accountScopeKey: 'acct');
      await iptvProvider.addLocalSource(
        const IptvSource(
          id: 'home',
          name: 'TV',
          m3uUrl: 'http://10.0.10.48:1905/interface.m3u',
          epgUrl: 'http://10.0.10.48:1905/playback.xml',
        ),
      );

      await tester.pumpWidget(
        InputModeTracker(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<AppSessionController>.value(value: sessionController),
              ChangeNotifierProvider<IptvProvider>.value(value: iptvProvider),
            ],
            child: const MaterialApp(home: IptvSourcesScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TV'), findsOneWidget);
      expect(find.text('尚未添加本地 IPTV 订阅'), findsNothing);
      expect(find.text('添加 IPTV 源'), findsNothing);
      expect(find.byTooltip('添加 IPTV 源'), findsOneWidget);
      expect(find.byTooltip('编辑'), findsOneWidget);
      expect(find.byTooltip('删除'), findsOneWidget);
      expect(find.byTooltip('刷新频道列表'), findsOneWidget);
      expect(find.text('直播源由同步服务器管理，请在手机或电脑端添加或编辑。'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      iptvProvider.dispose();
      sessionController.dispose();
      await tester.runAsync(() async {
        await mounts.dispose();
        await db.close();
      });
    }
  });

  testWidgets('Offline mode IptvSourcesScreen manages single local list without cloud split', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final mounts = MountManager(MountRegistry(db));
    final sessionController = AppSessionController(db: db, mountManager: mounts);
    sessionController.debugSetStateForTesting(mode: AppLoginMode.offline);

    final iptvProvider = IptvProvider(
      httpClientFactory: () => MockClient((_) async => http.Response.bytes(utf8.encode(sampleM3u), 200)),
    );

    try {
      await tester.pumpWidget(
        InputModeTracker(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<AppSessionController>.value(value: sessionController),
              ChangeNotifierProvider<IptvProvider>.value(value: iptvProvider),
            ],
            child: const MaterialApp(home: IptvSourcesScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('云端同步直播源'), findsNothing);
      expect(find.text('本地直播源'), findsNothing);
      expect(find.text('尚未添加 IPTV 订阅'), findsOneWidget);
      expect(find.text('添加 IPTV 源'), findsOneWidget);
      expect(find.byTooltip('添加 IPTV 源'), findsNothing);

      await tester.tap(find.text('添加 IPTV 源'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AlertDialog, '添加 IPTV 源'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, '显示名称（可选）'), '本地测试源');
      await tester.enterText(find.widgetWithText(TextFormField, 'M3U / TXT 订阅地址 *'), 'http://127.0.0.1:1905/local.m3u');
      await tester.tap(find.text('校验并保存'));
      await tester.pumpAndSettle();

      expect(find.text('本地测试源'), findsOneWidget);
      expect(find.text('尚未添加 IPTV 订阅'), findsNothing);
      expect(iptvProvider.localSources, hasLength(1));
      expect(find.text('添加 IPTV 源'), findsNothing);
      expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('添加 IPTV 源')), findsOneWidget);
      await iptvProvider.removeLocalSource(iptvProvider.localSources.single.id);
      await tester.pumpAndSettle();
      expect(find.text('添加 IPTV 源'), findsOneWidget);
      expect(find.byTooltip('添加 IPTV 源'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      iptvProvider.dispose();
      sessionController.dispose();
      await tester.runAsync(() async {
        await mounts.dispose();
        await db.close();
      });
    }
  });
}
