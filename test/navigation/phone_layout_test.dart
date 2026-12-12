import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/library/local_library_client.dart';
import 'package:dsplay/media/ids.dart';
import 'package:dsplay/media/library_filter_result.dart';
import 'package:dsplay/media/library_query.dart';
import 'package:dsplay/media/media_backend.dart';
import 'package:dsplay/media/media_hub.dart';
import 'package:dsplay/media/media_item.dart';
import 'package:dsplay/media/media_kind.dart';
import 'package:dsplay/media/media_library.dart';
import 'package:dsplay/media/media_server_client.dart';
import 'package:dsplay/media/media_sort.dart';
import 'package:dsplay/media/server_capabilities.dart';
import 'package:dsplay/navigation/navigation_tabs.dart';
import 'package:dsplay/providers/discover_provider.dart';
import 'package:dsplay/providers/hidden_libraries_provider.dart';
import 'package:dsplay/providers/libraries_provider.dart';
import 'package:dsplay/providers/multi_server_provider.dart';
import 'package:dsplay/screens/libraries/tabs/library_browse_tab.dart';
import 'package:dsplay/screens/phone/phone_library_screen.dart';
import 'package:dsplay/screens/phone/phone_servers_screen.dart';
import 'package:dsplay/screens/search_screen.dart';
import 'package:dsplay/screens/settings/settings_screen.dart';
import 'package:dsplay/services/background_work_diagnostics_service.dart';
import 'package:dsplay/services/data_aggregation_service.dart';
import 'package:dsplay/services/multi_server_manager.dart';
import 'package:dsplay/services/settings_service.dart';
import 'package:dsplay/services/storage_service.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/storage/storage_mount.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/widgets/backend_badge.dart';
import 'package:dsplay/utils/media_server_http_client.dart';
import 'package:dsplay/utils/platform_detector.dart';
import 'package:dsplay/widgets/overlay_sheet.dart';

import '../test_helpers/multi_server_fixtures.dart';
import '../test_helpers/prefs.dart';

class _FakeMountRegistry extends MountRegistry {
  _FakeMountRegistry(super.db, this._mounts);

  final List<StorageMount> _mounts;

  @override
  Future<List<StorageMount>> list() async => _mounts;

  @override
  Stream<List<StorageMount>> watch() => Stream.value(_mounts);
}

class _FakeLibraryClient implements MediaServerClient {
  _FakeLibraryClient({required ServerId id, required this.serverName, required this.backend, required this.libraries})
    : _serverId = id;

  final ServerId _serverId;
  final List<MediaLibrary> libraries;

  @override
  ServerId get serverId => _serverId;

  @override
  final String? serverName;

  @override
  final MediaBackend backend;

  @override
  ServerCapabilities get capabilities =>
      backend == MediaBackend.emby ? ServerCapabilities.emby : ServerCapabilities.plex;

  @override
  Future<List<MediaLibrary>> fetchLibraries() async => libraries;

  @override
  Future<List<MediaItem>> fetchContinueWatching({int? count = 20, Set<String> excludedLibraryIds = const {}}) async =>
      const [];

  @override
  Future<List<MediaHub>> fetchGlobalHubs({
    int limit = defaultHubPreviewLimit,
    bool includePlaybackHubs = true,
    HubFetchDiagnostics? diagnostics,
  }) async => const [];

  @override
  Future<LibraryFilterResult> fetchLibraryFiltersWithValues(String libraryId, {MediaKind? libraryKind}) async =>
      LibraryFilterResult.empty;

  @override
  Future<List<MediaSort>> fetchSortOptions(String libraryId, {String? libraryType}) async => const [];

  @override
  Future<LibraryPage<MediaItem>> fetchLibraryPagedContent(
    String libraryId, {
    required LibraryQuery query,
    MediaKind? libraryKind,
    AbortController? abort,
  }) async => const LibraryPage<MediaItem>(items: [], totalCount: 0);

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('zh'));

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    await StorageService.getInstance();
    TvDetectionService.debugReset();
    await LocaleSettings.setLocale(AppLocale.zh);
  });

  tearDown(() {
    TvDetectionService.debugReset();
  });

  group('Phone navigation tabs', () {
    test('online phone tabs are 影视库, 服务器, 直播, 设置 in fixed order', () {
      final tabs = NavigationTab.getPhoneVisibleTabs(isOffline: false);
      expect(tabs.map((t) => t.id).toList(), const [
        NavigationTabId.discover,
        NavigationTabId.servers,
        NavigationTabId.iptv,
        NavigationTabId.settings,
      ]);
      expect(tabs.map((t) => t.getLabel()).toList(), const ['影视库', '服务器', '直播', '设置']);
      expect(
        tabs.any((t) => t.id == NavigationTabId.search),
        isFalse,
        reason: 'search is a top search box on the library page, not a bottom tab',
      );
    });

    test('offline phone tabs keep downloads, TV, and settings', () {
      final tabs = NavigationTab.getPhoneVisibleTabs(isOffline: true);
      expect(tabs.map((t) => t.id).toList(), const [
        NavigationTabId.downloads,
        NavigationTabId.iptv,
        NavigationTabId.settings,
      ]);
    });

    test('resolvePhoneDefaultTab falls back to discover online and downloads offline', () {
      expect(
        NavigationTab.resolvePhoneDefaultTab(isOffline: false, preferredStartup: NavigationTabId.libraries),
        NavigationTabId.discover,
      );
      expect(
        NavigationTab.resolvePhoneDefaultTab(isOffline: false, preferredStartup: NavigationTabId.servers),
        NavigationTabId.servers,
      );
      expect(
        NavigationTab.resolvePhoneDefaultTab(isOffline: true, preferredStartup: NavigationTabId.discover),
        NavigationTabId.downloads,
      );
    });
  });

  group('PhoneLibraryScreen', () {
    testWidgets('shows 添加媒体源 empty state when no mounts exist', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final mountRegistry = _FakeMountRegistry(db, const []);
      final mountManager = MountManager(mountRegistry);
      final manager = MultiServerManager();
      final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
      final hiddenLibraries = HiddenLibrariesProvider();
      final librariesProvider = LibrariesProvider();
      final discoverProvider = DiscoverProvider(
        multiServer,
        hiddenLibraries,
        librariesProvider,
        profileId: null,
        isProfileBinding: () => false,
      );
      addTearDown(() async {
        discoverProvider.dispose();
        librariesProvider.dispose();
        hiddenLibraries.dispose();
        multiServer.dispose();
        manager.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              Provider<MountManager>.value(value: mountManager),
              ChangeNotifierProvider<MultiServerProvider>.value(value: multiServer),
              ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
              ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
              ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
            ],
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark),
              home: const OverlaySheetHost(canPop: false, child: PhoneLibraryScreen()),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('欢迎使用 DSplay'), findsOneWidget);
      expect(find.text('添加媒体源'), findsOneWidget);
    });

    testWidgets('shows real library category chips when mounts and primary libraries exist', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final mount = const StorageMount(
        id: 'local-1',
        kind: StorageKind.local,
        displayName: '本地影片',
        config: {'rootPath': '/movies'},
      );
      final mountManager = MountManager(_FakeMountRegistry(db, [mount]));

      final primaryLibs = [
        MediaLibrary(
          id: 'movie',
          backend: MediaBackend.plex,
          title: '电影',
          kind: MediaKind.movie,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
        MediaLibrary(
          id: 'show',
          backend: MediaBackend.plex,
          title: '电视剧',
          kind: MediaKind.show,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
        MediaLibrary(
          id: 'anime',
          backend: MediaBackend.plex,
          title: '动漫',
          kind: MediaKind.show,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
        MediaLibrary(
          id: 'variety',
          backend: MediaBackend.plex,
          title: '综艺',
          kind: MediaKind.show,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
        MediaLibrary(
          id: 'pending',
          backend: MediaBackend.plex,
          title: '未匹配',
          kind: MediaKind.unknown,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
      ];

      final client = _FakeLibraryClient(
        id: ServerId(LocalLibraryClient.localServerId),
        serverName: '本地媒体库',
        backend: MediaBackend.plex,
        libraries: primaryLibs,
      );
      final (:manager, :provider) = testMultiServer(clients: [client]);
      final hiddenLibraries = HiddenLibrariesProvider();
      await hiddenLibraries.ensureInitialized();
      final librariesProvider = LibrariesProvider()..initialize(provider.aggregationService);
      await librariesProvider.refresh();
      final discoverProvider = DiscoverProvider(
        provider,
        hiddenLibraries,
        librariesProvider,
        profileId: null,
        isProfileBinding: () => false,
      );
      addTearDown(() async {
        discoverProvider.dispose();
        librariesProvider.dispose();
        hiddenLibraries.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              Provider<MountManager>.value(value: mountManager),
              ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
              ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
              ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
              ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
            ],
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark),
              home: const OverlaySheetHost(canPop: false, child: PhoneLibraryScreen()),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('添加媒体源'), findsNothing);
      expect(find.text('全部'), findsOneWidget);
      expect(find.text('电影'), findsOneWidget);
      expect(find.text('电视剧'), findsOneWidget);
      expect(find.text('动漫'), findsOneWidget);
      expect(find.text('综艺'), findsOneWidget);
      expect(find.text('未匹配'), findsOneWidget);
    });

    testWidgets('the library top search box opens the search screen', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      const mount = StorageMount(
        id: 'local-1',
        kind: StorageKind.local,
        displayName: '本地影片',
        config: {'rootPath': '/movies'},
      );
      final mountManager = MountManager(_FakeMountRegistry(db, [mount]));
      final client = _FakeLibraryClient(
        id: ServerId(LocalLibraryClient.localServerId),
        serverName: '本地媒体库',
        backend: MediaBackend.plex,
        libraries: [
          MediaLibrary(
            id: 'movie',
            backend: MediaBackend.plex,
            title: '电影',
            kind: MediaKind.movie,
            serverId: LocalLibraryClient.localServerId,
            serverName: '本地媒体库',
          ),
        ],
      );
      final (:manager, :provider) = testMultiServer(clients: [client]);
      final hiddenLibraries = HiddenLibrariesProvider();
      await hiddenLibraries.ensureInitialized();
      final librariesProvider = LibrariesProvider()..initialize(provider.aggregationService);
      await librariesProvider.refresh();
      final discoverProvider = DiscoverProvider(
        provider,
        hiddenLibraries,
        librariesProvider,
        profileId: null,
        isProfileBinding: () => false,
      );
      addTearDown(() async {
        discoverProvider.dispose();
        librariesProvider.dispose();
        hiddenLibraries.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              Provider<MountManager>.value(value: mountManager),
              ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
              ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
              ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
              ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
            ],
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark),
              home: const OverlaySheetHost(canPop: false, child: PhoneLibraryScreen()),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final searchBox = find.byKey(const Key('phone_library_search_box'));
      expect(searchBox, findsOneWidget);
      await tester.tap(searchBox);
      await tester.pumpAndSettle();

      expect(find.byType(SearchScreen), findsOneWidget);
    });

    testWidgets('clips selected category browse grid below category chips on phone', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      const mount = StorageMount(
        id: 'local-1',
        kind: StorageKind.local,
        displayName: '本地影片',
        config: {'rootPath': '/movies'},
      );
      final mountManager = MountManager(_FakeMountRegistry(db, [mount]));

      final primaryLibs = [
        MediaLibrary(
          id: 'movie',
          backend: MediaBackend.plex,
          title: '电影',
          kind: MediaKind.movie,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
        MediaLibrary(
          id: 'anime',
          backend: MediaBackend.plex,
          title: '动漫',
          kind: MediaKind.show,
          serverId: LocalLibraryClient.localServerId,
          serverName: '本地媒体库',
        ),
      ];

      final client = _FakeLibraryClient(
        id: ServerId(LocalLibraryClient.localServerId),
        serverName: '本地媒体库',
        backend: MediaBackend.plex,
        libraries: primaryLibs,
      );
      final (:manager, :provider) = testMultiServer(clients: [client]);
      final hiddenLibraries = HiddenLibrariesProvider();
      await hiddenLibraries.ensureInitialized();
      final librariesProvider = LibrariesProvider()..initialize(provider.aggregationService);
      await librariesProvider.refresh();
      final discoverProvider = DiscoverProvider(
        provider,
        hiddenLibraries,
        librariesProvider,
        profileId: null,
        isProfileBinding: () => false,
      );
      addTearDown(() async {
        discoverProvider.dispose();
        librariesProvider.dispose();
        hiddenLibraries.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              Provider<MountManager>.value(value: mountManager),
              ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
              ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
              ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
              ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
            ],
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
              home: const OverlaySheetHost(canPop: false, child: PhoneLibraryScreen()),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('动漫'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final browseFinder = find.byType(LibraryBrowseTab);
      expect(browseFinder, findsOneWidget);

      final clipAncestors = find.ancestor(of: browseFinder, matching: find.byType(ClipRect));
      expect(clipAncestors, findsAtLeastNWidgets(1));

      final scrollViewFinder = find.descendant(of: browseFinder, matching: find.byType(CustomScrollView));
      expect(scrollViewFinder, findsOneWidget);
      final scrollView = tester.widget<CustomScrollView>(scrollViewFinder);
      expect(scrollView.clipBehavior, Clip.hardEdge);
    });
  });

  group('PhoneServersScreen', () {
    testWidgets('shows 添加媒体服务器 empty state when no external servers exist', (tester) async {
      final (:manager, :provider) = testMultiServer();
      final hiddenLibraries = HiddenLibrariesProvider();
      final librariesProvider = LibrariesProvider();
      addTearDown(() {
        librariesProvider.dispose();
        hiddenLibraries.dispose();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
              ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
              ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
            ],
            child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const PhoneServersScreen()),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('暂未添加媒体服务器'), findsOneWidget);
      expect(find.text('添加媒体服务器'), findsOneWidget);
    });

    testWidgets('shows connected external media servers and their libraries', (tester) async {
      final embyClient = _FakeLibraryClient(
        id: ServerId('emby-1'),
        serverName: 'Emby 家庭影音',
        backend: MediaBackend.emby,
        libraries: const [
          MediaLibrary(
            id: 'lib-1',
            backend: MediaBackend.emby,
            title: '电影',
            kind: MediaKind.movie,
            serverId: 'emby-1',
            serverName: 'Emby 家庭影音',
          ),
        ],
      );
      final (:manager, :provider) = testMultiServer(clients: [embyClient]);
      final hiddenLibraries = HiddenLibrariesProvider();
      await hiddenLibraries.ensureInitialized();
      final librariesProvider = LibrariesProvider()..initialize(provider.aggregationService);
      await librariesProvider.refresh();
      addTearDown(() {
        librariesProvider.dispose();
        hiddenLibraries.dispose();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
              ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibraries),
              ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
            ],
            child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const PhoneServersScreen()),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('暂未添加媒体服务器'), findsNothing);
      expect(find.text('Emby 家庭影音'), findsOneWidget);
      expect(find.text('已连接'), findsOneWidget);
      expect(find.byType(BackendIconBadge), findsOneWidget);
      expect(find.byTooltip('添加外部服务器'), findsOneWidget);
      expect(find.text('添加媒体服务器'), findsNothing);
    });
  });

  group('Phone SettingsScreen', () {
    testWidgets('renders phone grouped layout sections on phone viewport', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      final librariesProvider = LibrariesProvider();
      final diagnostics = BackgroundWorkDiagnosticsService.forTesting(supported: false);
      addTearDown(() {
        diagnostics.dispose();
        librariesProvider.dispose();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: ChangeNotifierProvider<LibrariesProvider>.value(
            value: librariesProvider,
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
              home: SettingsScreen(backgroundWorkDiagnosticsService: diagnostics),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('常规与外观'), findsOneWidget);
      expect(find.text('媒体与播放'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('下载与设备'), 200);
      expect(find.text('下载与设备'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('系统'), 200);
      expect(find.text('系统'), findsOneWidget);
    });
  });
}
