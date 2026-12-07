import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:ttplay/connection/connection_registry.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/focus/focusable_wrapper.dart';
import 'package:ttplay/focus/input_mode_tracker.dart';
import 'package:ttplay/i18n/strings.g.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/library/library_scan_service.dart';
import 'package:ttplay/library/library_scanner.dart';
import 'package:ttplay/media/ids.dart';
import 'package:ttplay/media/media_backend.dart';
import 'package:ttplay/media/media_hub.dart';
import 'package:ttplay/media/media_item.dart';
import 'package:ttplay/media/media_kind.dart';
import 'package:ttplay/media/media_library.dart';
import 'package:ttplay/media/media_person.dart';
import 'package:ttplay/media/media_server_client.dart';
import 'package:ttplay/media/server_capabilities.dart';
import 'package:ttplay/profiles/active_profile_provider.dart';
import 'package:ttplay/profiles/plex_home_service.dart';
import 'package:ttplay/profiles/profile_connection_registry.dart';
import 'package:ttplay/profiles/profile_registry.dart';
import 'package:ttplay/providers/account_preferences_controller.dart';
import 'package:ttplay/providers/discover_provider.dart';
import 'package:ttplay/providers/download_provider.dart';
import 'package:ttplay/providers/hidden_libraries_provider.dart';
import 'package:ttplay/providers/libraries_provider.dart';
import 'package:ttplay/providers/multi_server_provider.dart';
import 'package:ttplay/providers/seerr_account_provider.dart';
import 'package:ttplay/providers/theme_provider.dart';
import 'package:ttplay/providers/trackers_provider.dart';
import 'package:ttplay/screens/search_screen.dart';
import 'package:ttplay/screens/settings/settings_screen.dart';
import 'package:ttplay/screens/storage/mounts_screen.dart';
import 'package:ttplay/services/credential_vault.dart';
import 'package:ttplay/services/download_manager_service.dart';
import 'package:ttplay/services/download_storage_service.dart';
import 'package:ttplay/services/multi_server_manager.dart';
import 'package:ttplay/services/settings_service.dart' as app_settings;
import 'package:ttplay/services/storage_service.dart';
import 'package:ttplay/services/supporter/supporter_mode.dart';
import 'package:ttplay/services/supporter/supporter_service.dart';
import 'package:ttplay/session/app_session_controller.dart';
import 'package:ttplay/session/app_session_models.dart';
import 'package:ttplay/storage/mount_manager.dart';
import 'package:ttplay/storage/mount_registry.dart';
import 'package:ttplay/theme/mono_theme.dart';
import 'package:ttplay/utils/media_server_http_client.dart';
import 'package:ttplay/utils/platform_detector.dart';
import 'package:ttplay/widgets/account_avatar.dart';
import 'package:ttplay/widgets/focusable_media_card.dart';
import 'package:ttplay/widgets/source_settings_page.dart';
import 'package:ttplay/widgets/tv_remote_hint_bar.dart';

import '../test_helpers/io_fakes.dart';
import '../test_helpers/media_items.dart';
import '../test_helpers/multi_server_fixtures.dart';
import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PathProviderPlatform originalPathProvider;
  late Directory temporaryDirectory;

  setUpAll(() async {
    originalPathProvider = PathProviderPlatform.instance;
    await LocaleSettings.setLocale(AppLocale.zh);
  });

  setUp(() async {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    app_settings.SettingsService.resetForTesting();
    DownloadStorageService.resetForTesting();
    temporaryDirectory = await Directory.systemTemp.createTemp('plezy_tv_v3_redesign_test_');
    PathProviderPlatform.instance = FakePathProvider(temporaryDirectory);
    TvDetectionService.debugSetAppleTVOverride(true);
    await StorageService.getInstance();
    await app_settings.SettingsService.getInstance();
  });

  tearDown(() async {
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.setForceTVSync(false);
    DownloadStorageService.resetForTesting();
    app_settings.SettingsService.resetForTesting();
    PathProviderPlatform.instance = originalPathProvider;
    if (temporaryDirectory.existsSync()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  testWidgets('TvRemoteHintBar renders keycaps and optional hint while excluding focus', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(MonoPalette.dark),
        home: const Scaffold(body: Center(child: TvRemoteHintBar(extraHint: '长按 / 菜单 选线路与收藏'))),
      ),
    );

    expect(find.text('↑↓←→'), findsOneWidget);
    expect(find.text('OK'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);
    expect(find.text('长按 / 菜单 选线路与收藏'), findsOneWidget);
    final excludeFocus = tester.widget<ExcludeFocus>(
      find.descendant(of: find.byType(TvRemoteHintBar), matching: find.byType(ExcludeFocus)),
    );
    expect(excludeFocus.excluding, isTrue);
  });

  testWidgets('TV dual-pane settings renders TV快捷设置 with 3 theme cards and switches', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final connections = ConnectionRegistry(database);
    final profileConnections = ProfileConnectionRegistry(database);
    final profiles = ProfileRegistry(database);
    final plexHome = PlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      plexHomeUserFetcher: (_) async => const [],
    );
    final activeProfile = ActiveProfileProvider(
      registry: profiles,
      plexHome: plexHome,
      connections: connections,
      profileConnections: profileConnections,
    );
    final libraries = _FixtureLibrariesProvider(const []);
    final hiddenLibraries = HiddenLibrariesProvider(storageService: _FakeHiddenLibrariesStorage());
    await hiddenLibraries.ensureInitialized();
    final supporter = SupporterService.forTesting(availability: SupporterAvailability.hidden);
    final theme = ThemeProvider(supporter: supporter);
    final trackers = TrackersProvider(httpClientFactory: () => FakeHttpClient(HttpStatus.ok, const <int>[]));
    final seerr = SeerrAccountProvider();
    final accountPreferences = AccountPreferencesController();
    final settingsService = app_settings.SettingsService.instance;
    await tester.runAsync(() => DownloadStorageService.instance.initialize(settingsService));
    final downloadManager = DownloadManagerService(
      database: database,
      storageService: _WritableDownloadStorage(),
      clientResolver: (_, {clientScopeId}) => null,
      downloadsSupportedOverride: false,
    )..recoveryFuture = Future<void>.value();
    final downloadProvider = DownloadProvider.forTesting(downloadManager: downloadManager, database: database);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      downloadProvider.dispose();
      downloadManager.dispose();
      libraries.dispose();
      hiddenLibraries.dispose();
      theme.dispose();
      supporter.dispose();
      trackers.dispose();
      seerr.dispose();
      activeProfile.dispose();
      accountPreferences.dispose();
      await plexHome.dispose();
      await database.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
            ChangeNotifierProvider<LibrariesProvider>.value(value: libraries),
            ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
            ChangeNotifierProvider<TrackersProvider>.value(value: trackers),
            ChangeNotifierProvider<SeerrAccountProvider>.value(value: seerr),
            ChangeNotifierProvider<DownloadProvider>.value(value: downloadProvider),
            ChangeNotifierProvider<AccountPreferencesController>.value(value: accountPreferences),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark),
              home: const SettingsScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('账号与概览'), findsOneWidget);
    expect(find.text('TV快捷设置'), findsOneWidget);
    expect(find.text('常规'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('账号与概览')).dy,
      lessThan(tester.getTopLeft(find.text('TV快捷设置')).dy),
    );
    expect(
      tester.getTopLeft(find.text('TV快捷设置')).dy,
      lessThan(tester.getTopLeft(find.text('常规')).dy),
    );
    expect(
      tester.getTopLeft(find.text('控制与高级')).dy,
      lessThan(tester.getTopLeft(find.text('更新与关于')).dy),
    );
    expect(find.text('未登录云端账号'), findsOneWidget);
    expect(find.text('手机扫码登录'), findsOneWidget);

    await tester.tap(find.text('TV快捷设置'));
    await tester.pumpAndSettle();

    expect(find.text('TV 大屏主题（推荐 OLED 纯黑）'), findsOneWidget);
    expect(find.text('TV 高频选项'), findsOneWidget);
    expect(find.text('OLED 纯黑（TV 推荐）'), findsOneWidget);
    expect(find.text('影院深色'), findsOneWidget);
    expect(find.text('清透浅色'), findsOneWidget);
    expect(find.textContaining('客厅'), findsNothing);

    await tester.tap(find.text('清透浅色'));
    await tester.pumpAndSettle();
    expect(theme.themeMode, app_settings.ThemeMode.light);

    final hwBefore = settingsService.read(app_settings.SettingsService.enableHardwareDecoding);
    await tester.tap(find.text(t.settings.hardwareDecoding));
    await tester.pumpAndSettle();
    expect(settingsService.read(app_settings.SettingsService.enableHardwareDecoding), !hwBefore);

    // Verify D-pad right from left category pill enters theme cards cleanly
    final quickWrapper = tester.widget<FocusableWrapper>(
      find.ancestor(of: find.text('TV快捷设置'), matching: find.byType(FocusableWrapper)),
    );
    quickWrapper.focusNode!.requestFocus();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_nav_tv_quick');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tv_theme_oled');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tv_theme_dark');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(theme.themeMode, app_settings.ThemeMode.dark);

    // Verify arrowLeft returns back to theme_oled then left category rail
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'tv_theme_oled');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_nav_tv_quick');

    // Verify arrowDown x4 switches active category to 媒体源与刮削 and arrowRight enters right detail pane
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_nav_sources');
    expect(find.text(t.storage.title), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('settings_nav_sources'));
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('TV signed-in account hero renders contrasting avatar and supports D-pad action navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final connections = ConnectionRegistry(database);
    final profileConnections = ProfileConnectionRegistry(database);
    final profiles = ProfileRegistry(database);
    final plexHome = PlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      plexHomeUserFetcher: (_) async => const [],
    );
    final activeProfile = ActiveProfileProvider(
      registry: profiles,
      plexHome: plexHome,
      connections: connections,
      profileConnections: profileConnections,
    );
    final libraries = _FixtureLibrariesProvider(const []);
    final hiddenLibraries = HiddenLibrariesProvider(storageService: _FakeHiddenLibrariesStorage());
    await hiddenLibraries.ensureInitialized();
    final supporter = SupporterService.forTesting(availability: SupporterAvailability.hidden);
    final theme = ThemeProvider(supporter: supporter);
    final trackers = TrackersProvider(httpClientFactory: () => FakeHttpClient(HttpStatus.ok, const <int>[]));
    final seerr = SeerrAccountProvider();
    final accountPreferences = AccountPreferencesController();
    final sessionController = AppSessionController(
      db: database,
      initialMode: AppLoginMode.selfHosted,
      initialSelfHostedSession: SelfHostedSession(
        serverUrl: 'http://123.57.195.60:20001',
        username: 'test',
        accessToken: 'tok',
      ),
    );
    final settingsService = app_settings.SettingsService.instance;
    await tester.runAsync(() => DownloadStorageService.instance.initialize(settingsService));
    final downloadManager = DownloadManagerService(
      database: database,
      storageService: _WritableDownloadStorage(),
      clientResolver: (_, {clientScopeId}) => null,
      downloadsSupportedOverride: false,
    )..recoveryFuture = Future<void>.value();
    final downloadProvider = DownloadProvider.forTesting(downloadManager: downloadManager, database: database);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      sessionController.dispose();
      downloadProvider.dispose();
      downloadManager.dispose();
      libraries.dispose();
      hiddenLibraries.dispose();
      theme.dispose();
      supporter.dispose();
      trackers.dispose();
      seerr.dispose();
      activeProfile.dispose();
      accountPreferences.dispose();
      await plexHome.dispose();
      await database.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<AppSessionController>.value(value: sessionController),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
            ChangeNotifierProvider<LibrariesProvider>.value(value: libraries),
            ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
            ChangeNotifierProvider<TrackersProvider>.value(value: trackers),
            ChangeNotifierProvider<SeerrAccountProvider>.value(value: seerr),
            ChangeNotifierProvider<DownloadProvider>.value(value: downloadProvider),
            ChangeNotifierProvider<AccountPreferencesController>.value(value: accountPreferences),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark),
              home: const SettingsScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('test'), findsOneWidget);
    expect(find.text('123.57.195.60'), findsOneWidget);
    expect(find.text('已同步'), findsOneWidget);
    expect(find.text('立即同步'), findsOneWidget);
    expect(find.text('账号管理与退出'), findsOneWidget);

    final avatar = tester.widget<CircleAvatar>(
      find.descendant(of: find.byType(AccountAvatar), matching: find.byType(CircleAvatar)),
    );
    expect(avatar.backgroundColor, isNotNull);
    expect(avatar.backgroundColor, isNot(equals(Colors.transparent)));
    expect(avatar.backgroundColor, isNot(equals(MonoPalette.dark.surface)));

    final accountWrapper = tester.widget<FocusableWrapper>(
      find.ancestor(of: find.text('账号与概览'), matching: find.byType(FocusableWrapper)),
    );
    accountWrapper.focusNode!.requestFocus();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_nav_account');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_ttplay-account');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_ttplay-account-manage');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_ttplay-account');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings_nav_account');
  });

  testWidgets('forced-TV (non-Apple TV) settings hides 下载 category while keeping 控制与高级', (tester) async {
    TvDetectionService.debugSetAppleTVOverride(null);
    await TvDetectionService.getInstance(forceTv: true);
    addTearDown(TvDetectionService.debugReset);

    expect(PlatformDetector.isTV(), isTrue);
    expect(PlatformDetector.isAppleTV(), isFalse);

    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final connections = ConnectionRegistry(database);
    final profileConnections = ProfileConnectionRegistry(database);
    final profiles = ProfileRegistry(database);
    final plexHome = PlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      plexHomeUserFetcher: (_) async => const [],
    );
    final activeProfile = ActiveProfileProvider(
      registry: profiles,
      plexHome: plexHome,
      connections: connections,
      profileConnections: profileConnections,
    );
    final libraries = _FixtureLibrariesProvider(const []);
    final hiddenLibraries = HiddenLibrariesProvider(storageService: _FakeHiddenLibrariesStorage());
    await hiddenLibraries.ensureInitialized();
    final supporter = SupporterService.forTesting(availability: SupporterAvailability.hidden);
    final theme = ThemeProvider(supporter: supporter);
    final trackers = TrackersProvider(httpClientFactory: () => FakeHttpClient(HttpStatus.ok, const <int>[]));
    final seerr = SeerrAccountProvider();
    final accountPreferences = AccountPreferencesController();
    final settingsService = app_settings.SettingsService.instance;
    await tester.runAsync(() => DownloadStorageService.instance.initialize(settingsService));
    final downloadManager = DownloadManagerService(
      database: database,
      storageService: _WritableDownloadStorage(),
      clientResolver: (_, {clientScopeId}) => null,
      downloadsSupportedOverride: false,
    )..recoveryFuture = Future<void>.value();
    final downloadProvider = DownloadProvider.forTesting(downloadManager: downloadManager, database: database);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      downloadProvider.dispose();
      downloadManager.dispose();
      libraries.dispose();
      hiddenLibraries.dispose();
      theme.dispose();
      supporter.dispose();
      trackers.dispose();
      seerr.dispose();
      activeProfile.dispose();
      accountPreferences.dispose();
      await plexHome.dispose();
      await database.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
            ChangeNotifierProvider<LibrariesProvider>.value(value: libraries),
            ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
            ChangeNotifierProvider<TrackersProvider>.value(value: trackers),
            ChangeNotifierProvider<SeerrAccountProvider>.value(value: seerr),
            ChangeNotifierProvider<DownloadProvider>.value(value: downloadProvider),
            ChangeNotifierProvider<AccountPreferencesController>.value(value: accountPreferences),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark),
              home: const SettingsScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('下载'), findsNothing);
    expect(find.text('控制与高级'), findsOneWidget);

    await tester.tap(find.text('控制与高级'));
    await tester.pumpAndSettle();
    expect(find.text(t.settings.companionRemoteServer), findsOneWidget);
  });

  testWidgets('TV search split pane renders embedded keyboard, recommendations, and grid poster results', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final recItem = testMediaItem(
      id: 'rec_1',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Featured Living Room Film',
      serverId: 's1',
      serverName: 'Home',
    );
    final client = _FakeSearchClient([
      testMediaItem(
        id: 'm4k',
        backend: MediaBackend.plex,
        kind: MediaKind.movie,
        title: '4K Test Film',
        serverId: 's1',
        serverName: 'Home',
      ),
    ]);
    final serverManager = MultiServerManager();
    serverManager.debugRegisterClientForTesting(client);
    final multiServer = testMultiServerProvider(serverManager);
    final libraries = _FixtureLibrariesProvider(const []);
    final hiddenLibraries = HiddenLibrariesProvider(storageService: _FakeHiddenLibrariesStorage());
    await hiddenLibraries.ensureInitialized();
    final discoverProvider = _FakeDiscoverProvider(onDeck: [recItem]);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      discoverProvider.dispose();
      multiServer.dispose();
      serverManager.dispose();
      libraries.dispose();
      hiddenLibraries.dispose();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: multiServer),
            ChangeNotifierProvider<LibrariesProvider>.value(value: libraries),
            ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
            ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
          ],
          child: InputModeTracker(
            child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const SearchScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('快捷热词'), findsOneWidget);
    expect(find.text('拼音首字母 / 字母数字（即输即搜）'), findsOneWidget);
    expect(find.text('空格'), findsOneWidget);
    expect(find.text('退格'), findsOneWidget);
    expect(find.text('清空'), findsOneWidget);
    expect(find.text('TV 热门片源推荐'), findsOneWidget);
    expect(find.text('Featured Living Room Film'), findsOneWidget);

    // Type '4' then 'K' using embedded remote keys and confirm debounced search renders grid cards
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.text('K'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(client.queries, ['4K']);
    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsNothing);
    expect(find.text('4K Test Film'), findsOneWidget);
    final card = tester.widget<FocusableMediaCard>(find.byType(FocusableMediaCard).first);
    expect(card.viewModeOverride, app_settings.ViewMode.grid);

    // Clear resets back to recommendations; hot word triggers immediate search
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(find.text('TV 热门片源推荐'), findsOneWidget);

    await tester.tap(find.text('4K'));
    await tester.pumpAndSettle();
    expect(find.text('4K Test Film'), findsOneWidget);
  });

  testWidgets('TV MountsScreen uses Desktop-unified read-only layout without side QR panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    final manager = MountManager(registry);
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: manager);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      scans.dispose();
      await manager.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            Provider<MountManager>.value(value: manager),
            ChangeNotifierProvider<LibraryScanService>.value(value: scans),
          ],
          child: InputModeTracker(
            child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const MountsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SourceSettingsPage), findsOneWidget);
    expect(find.text('还没有已同步的存储挂载。请在电脑或手机端登录同一账号添加后自动同步。'), findsOneWidget);
    expect(find.text('手机扫码免输密码'), findsNothing);
    expect(find.text('添加新网盘或续期令牌'), findsNothing);
    expect(find.text('手机扫码登录同步片源'), findsNothing);
    expect(find.text('立即同步云端挂载'), findsNothing);
    expect(find.text(t.storage.addMount), findsNothing);
    expect(find.byTooltip(t.storage.addMount), findsNothing);
    expect(find.byTooltip(t.common.options), findsNothing);
    expect(find.text('刷新令牌'), findsNothing);
    expect(find.text(t.storage.remove), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

class _FixtureLibrariesProvider extends LibrariesProvider {
  _FixtureLibrariesProvider(this.libraries);

  @override
  final List<MediaLibrary> libraries;

  @override
  bool get hasLibraries => libraries.isNotEmpty;
}

class _WritableDownloadStorage extends Fake implements DownloadStorageService {
  @override
  Future<bool> isDirectoryWritable(Directory dir) async => true;
}

class _FakeHiddenLibrariesStorage implements StorageService {
  @override
  Set<String> getHiddenLibraries() => const <String>{};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSearchClient implements MediaServerClient {
  _FakeSearchClient(this.items);

  final List<MediaItem> items;
  final List<String> queries = [];

  @override
  ServerId get serverId => ServerId('s1');

  @override
  String? get serverName => 'Home';

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;

  @override
  Future<List<MediaItem>> searchItems(
    String query, {
    int limit = 100,
    AbortController? abort,
    Set<String> excludedLibraryIds = const {},
  }) async {
    queries.add(query);
    return items;
  }

  @override
  Future<List<MediaPerson>> searchPeople(
    String query, {
    int limit = 20,
    AbortController? abort,
    Set<String> excludedLibraryIds = const {},
  }) async => const [];

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDiscoverProvider extends ChangeNotifier implements DiscoverProvider {
  _FakeDiscoverProvider({this.onDeck = const []});

  @override
  final List<MediaItem> onDeck;

  @override
  List<MediaHub> get hubs => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
