import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/focus/input_mode_tracker.dart';
import 'package:ttplay/i18n/strings.g.dart';
import 'package:ttplay/media/ids.dart';
import 'package:ttplay/media/library_query.dart';
import 'package:ttplay/media/media_backend.dart';
import 'package:ttplay/media/media_hub.dart';
import 'package:ttplay/media/media_item.dart';
import 'package:ttplay/media/media_person.dart';
import 'package:ttplay/media/media_server_client.dart';
import 'package:ttplay/media/media_sort.dart';
import 'package:ttplay/media/server_capabilities.dart';
import 'package:ttplay/providers/companion_remote_provider.dart';
import 'package:ttplay/providers/multi_server_provider.dart';
import 'package:ttplay/screens/actor_media_screen.dart';
import 'package:ttplay/screens/hub_detail_screen.dart';
import 'package:ttplay/screens/storage/storage_browser_screen.dart';
import 'package:ttplay/screens/storage/storage_preview_screen.dart';
import 'package:ttplay/screens/ttplay_admin/ttplay_admin_guard.dart';
import 'package:ttplay/services/companion_remote/companion_remote_peer_service.dart';
import 'package:ttplay/services/companion_remote/lan_discovery_service.dart';
import 'package:ttplay/services/companion_remote/remote_auth_context.dart';
import 'package:ttplay/services/credential_vault.dart';
import 'package:ttplay/services/settings_service.dart';
import 'package:ttplay/storage/mount_manager.dart';
import 'package:ttplay/storage/mount_registry.dart';
import 'package:ttplay/storage/storage_driver.dart';
import 'package:ttplay/storage/storage_mount.dart';
import 'package:ttplay/storage/storage_path.dart';
import 'package:ttplay/theme/mono_theme.dart';
import 'package:ttplay/utils/media_server_http_client.dart';
import 'package:ttplay/utils/platform_detector.dart';
import 'package:ttplay/widgets/account_avatar.dart';
import 'package:ttplay/widgets/app_bar_back_button.dart';
import 'package:ttplay/widgets/desktop_app_bar.dart';
import 'package:ttplay/widgets/desktop_top_bar.dart';
import 'package:ttplay/widgets/focused_scroll_scaffold.dart';
import 'package:ttplay/widgets/source_settings_page.dart';

import '../test_helpers/multi_server_fixtures.dart';
import '../test_helpers/prefs.dart';

class _SilentDiscoveryService extends LanDiscoveryService {
  final StreamController<List<DiscoveredHost>> _hosts = StreamController<List<DiscoveredHost>>.broadcast(sync: true);

  @override
  Stream<List<DiscoveredHost>> startListeningForContexts(List<RemoteAuthContext> contexts) => _hosts.stream;

  @override
  void stopListening() {}

  @override
  void dispose() {
    _hosts.close();
    super.dispose();
  }
}

class _FakeBrowserDriver implements StorageDriver {
  @override
  StorageKind get kind => StorageKind.quark;

  @override
  Future<void> check() async {}

  @override
  Future<List<StorageEntry>> list(String path, {StorageEntry? parent}) async {
    if (path == StoragePath.root) {
      return [
        StorageEntry(path: '/Movies', name: 'Movies', isDirectory: true),
      ];
    }
    if (path == '/Movies') {
      return [
        StorageEntry(path: '/Movies/Film.mkv', name: 'Film.mkv', isDirectory: false, size: 1024),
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

class _FakeCompanionRemoteProvider extends CompanionRemoteProvider {
  _FakeCompanionRemoteProvider([this._activeLink = false])
    : super.forTesting(
        peerServiceFactory: CompanionRemotePeerService.new,
        discoveryServiceFactory: _SilentDiscoveryService.new,
      );

  bool _activeLink;

  @override
  bool get hasActiveControlLink => _activeLink;

  void setActiveLink(bool value) {
    _activeLink = value;
    notifyListeners();
  }
}

class _PreviewMountManager extends MountManager {
  _PreviewMountManager(super.registry)
    : super(driverFactory: (m, {bool useFallback = false}) => _FakeBrowserDriver());

  @override
  Future<Uri> streamUrl(StorageMount mount, StorageEntry entry, {bool bulk = false}) =>
      Future.error(StateError('preview disabled in widget test'));
}

class _FakeDetailClient implements MediaServerClient {
  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;

  @override
  Future<List<MediaSort>> fetchSortOptions(String libraryId, {String? libraryType}) async => const [];

  @override
  Future<List<MediaItem>> fetchMoreHubItems(String hubId, {int? limit}) async => const [];

  @override
  Future<LibraryPage<MediaItem>> fetchPersonMediaPage(
    String personId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async =>
      const LibraryPage<MediaItem>(items: [], totalCount: 0);

  @override
  Future<MediaPersonDetails> fetchPersonDetails(String personId, {AbortController? abort}) async =>
      MediaPersonDetails.empty;

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.debugReset();
  });

  tearDown(() {
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.debugReset();
  });

  Widget wrapTopBar({
    required _FakeCompanionRemoteProvider remote,
    VoidCallback? onOpenMounts,
  }) {
    return ChangeNotifierProvider<CompanionRemoteProvider>.value(
      value: remote,
      child: MaterialApp(
        theme: monoTheme(MonoPalette.oled),
        home: Scaffold(
          body: DesktopTopBar(
            title: '发现首页',
            onOpenSearch: () {},
            onRefresh: () {},
            onOpenMounts: onOpenMounts,
            onToggleFullscreen: () {},
          ),
        ),
      ),
    );
  }

  testWidgets('DesktopTopBar centers search pill, omits sync status pill and avatar, and opens remote menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await TvDetectionService.getInstance(forceTv: false);
    final remote = _FakeCompanionRemoteProvider();
    addTearDown(remote.dispose);

    var mountsOpened = 0;
    await tester.pumpWidget(
      wrapTopBar(
        remote: remote,
        onOpenMounts: () => mountsOpened++,
      ),
    );
    await tester.pumpAndSettle();

    // Sync status pill & trailing account avatar belong to the sidebar user card now.
    expect(find.byType(AccountAvatar), findsNothing);
    expect(find.byIcon(Symbols.person_rounded), findsNothing);
    expect(find.text('本地库模式'), findsNothing);
    expect(find.text('云端已对齐'), findsNothing);
    expect(find.text('同步中…'), findsNothing);

    // Search pill sits horizontally centered without colliding with title or right actions.
    final barRect = tester.getRect(find.byType(DesktopTopBar));
    final searchRect = tester.getRect(find.byKey(const Key('desktop_top_bar_search')));
    final titleRect = tester.getRect(find.text('发现首页'));
    final refreshRect = tester.getRect(find.byIcon(Symbols.refresh_rounded));
    expect((searchRect.center.dx - barRect.center.dx).abs(), lessThan(1.0));
    expect(titleRect.right, lessThan(searchRect.left));
    expect(searchRect.right, lessThan(refreshRect.left));

    // Verify centered placement also holds at narrower desktop width (860px).
    tester.view.physicalSize = const Size(860, 720);
    await tester.pumpAndSettle();
    final narrowBarRect = tester.getRect(find.byType(DesktopTopBar));
    final narrowSearchRect = tester.getRect(find.byKey(const Key('desktop_top_bar_search')));
    final narrowTitleRect = tester.getRect(find.text('发现首页'));
    final narrowRefreshRect = tester.getRect(find.byIcon(Symbols.refresh_rounded));
    expect((narrowSearchRect.center.dx - narrowBarRect.center.dx).abs(), lessThan(1.0));
    expect(narrowTitleRect.right, lessThan(narrowSearchRect.left));
    expect(narrowSearchRect.right, lessThan(narrowRefreshRect.left));

    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();

    // Storage mounts quick shortcut sits between remote control and fullscreen.
    final remoteBtn = find.byIcon(Symbols.devices_rounded);
    final mountsBtn = find.byIcon(Symbols.hard_drive_rounded);
    final fullscreenBtn = find.byIcon(Symbols.fullscreen_rounded);
    expect(mountsBtn, findsOneWidget);
    expect(find.byTooltip(t.storage.title), findsOneWidget);
    expect(tester.getTopLeft(remoteBtn).dx, lessThan(tester.getTopLeft(mountsBtn).dx));
    expect(tester.getTopLeft(mountsBtn).dx, lessThan(tester.getTopLeft(fullscreenBtn).dx));
    await tester.tap(mountsBtn);
    expect(mountsOpened, 1);

    // Idle remote control button is visible in the top-right action strip.
    expect(remoteBtn, findsOneWidget);
    expect(find.byTooltip(t.companionRemote.remoteDevices), findsOneWidget);
    expect(find.byKey(const Key('desktop_top_bar_remote_badge')), findsNothing);

    await tester.tap(remoteBtn);
    await tester.pumpAndSettle();
    expect(find.text(t.companionRemote.remoteDevices), findsOneWidget);

    // Dismiss popup route cleanly before verifying active link state.
    await tester.tapAt(const Offset(20, 200));
    await tester.pumpAndSettle();

    remote.setActiveLink(true);
    await tester.pumpAndSettle();
    expect(find.byIcon(Symbols.cast_connected_rounded), findsOneWidget);
    expect(find.byKey(const Key('desktop_top_bar_remote_badge')), findsOneWidget);
  });

  testWidgets('DesktopTopBar hides remote control button when TV controller UI is unsupported', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await TvDetectionService.getInstance(forceTv: true);
    final remote = _FakeCompanionRemoteProvider(true);
    addTearDown(remote.dispose);

    await tester.pumpWidget(wrapTopBar(remote: remote));
    await tester.pumpAndSettle();

    expect(find.byIcon(Symbols.devices_rounded), findsNothing);
    expect(find.byIcon(Symbols.cast_connected_rounded), findsNothing);
    expect(find.byKey(const Key('desktop_top_bar_remote_badge')), findsNothing);
  });

  testWidgets('SourceSettingsPage and FocusedScrollScaffold omit duplicate AppBar inside DesktopTopBarScope', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await TvDetectionService.getInstance(forceTv: false);

    // SourceSettingsPage inside DesktopTopBarScope omits AppBar and shows inline count + add button.
    var added = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
        home: DesktopTopBarScope(
          hasTopBar: true,
          child: SourceSettingsPage(
            title: '存储挂载',
            emptyIcon: Symbols.folder_rounded,
            emptyTitle: 'Empty',
            emptyDescription: 'Empty desc',
            addLabel: '添加挂载',
            onAdd: () => added++,
            itemCount: 2,
            itemBuilder: (_, idx) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('Item $idx'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(Symbols.arrow_back_rounded), findsNothing);
    expect(find.text('共 2 项'), findsOneWidget);
    await tester.tap(find.text('添加挂载'));
    expect(added, 1);

    // FocusedScrollScaffold inside DesktopTopBarScope omits AppBar while retaining actions.
    var actionTapped = 0;
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
          home: DesktopTopBarScope(
            hasTopBar: true,
            child: FocusedScrollScaffold(
              title: const Text('MPV 配置'),
              actions: [
                TextButton(onPressed: () => actionTapped++, child: const Text('重置')),
              ],
              slivers: const [
                SliverToBoxAdapter(child: Text('Body content')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(Symbols.arrow_back_rounded), findsNothing);
    expect(find.text('Body content'), findsOneWidget);
    await tester.tap(find.text('重置'));
    expect(actionTapped, 1);
  });

  testWidgets('StorageBrowserScreen omits inner back button inside DesktopTopBarScope and steps up on maybePop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    CredentialVault.resetKeyForTesting();
    await TvDetectionService.getInstance(forceTv: false);

    const mount = StorageMount(id: 'm1', kind: StorageKind.quark, displayName: '夸克测试');
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(mount);
    final mounts = MountManager(registry, driverFactory: (m, {bool useFallback = false}) => _FakeBrowserDriver());
    addTearDown(() async {
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      Provider<MountManager>.value(
        value: mounts,
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
            home: DesktopTopBarScope(
              hasTopBar: true,
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (ctx) => Scaffold(
                    body: ElevatedButton(
                      onPressed: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const StorageBrowserScreen(mount: mount, path: StoragePath.root),
                          ),
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(StorageBrowserScreen), findsOneWidget);
    expect(find.byIcon(Symbols.arrow_back_rounded), findsNothing);

    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('Film.mkv'), findsOneWidget);

    await Navigator.of(tester.element(find.byType(StorageBrowserScreen))).maybePop();
    await tester.pumpAndSettle();

    expect(find.byType(StorageBrowserScreen), findsOneWidget);
    expect(find.text('Movies'), findsOneWidget);
  });

  testWidgets(
    'DesktopTopBar adapts for Android Pad touch chrome (status-bar inset, hides Ctrl K & fullscreen, renders QR scanner, no overflow at narrow tablet width)',
    (tester) async {
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      await TvDetectionService.getInstance(forceTv: false);

      tester.view.physicalSize = const Size(620, 540);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final remote = _FakeCompanionRemoteProvider(true);
      addTearDown(remote.dispose);
      var qrTaps = 0;

      await tester.pumpWidget(
        ChangeNotifierProvider<CompanionRemoteProvider>.value(
          value: remote,
          child: MaterialApp(
            theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.android),
            home: MediaQuery(
              data: const MediaQueryData(size: Size(620, 540), padding: EdgeInsets.only(top: 28)),
              child: Scaffold(
                body: DesktopTopBar(
                  title: '发现首页',
                  onOpenSearch: () {},
                  onRefresh: () {},
                  onOpenMounts: () {},
                  onOpenQrScanner: () => qrTaps++,
                  onToggleFullscreen: null,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(DesktopTopBar)).height, 48.0 + 28.0);
      expect(find.text('Ctrl K'), findsNothing);
      expect(find.text('⌘ K'), findsNothing);
      expect(find.byIcon(Symbols.fullscreen_rounded), findsNothing);

      final qrBtn = find.byIcon(Symbols.qr_code_scanner_rounded);
      expect(qrBtn, findsOneWidget);
      await tester.tap(qrBtn);
      await tester.pump();
      expect(qrTaps, 1);
    },
  );

  testWidgets('HubDetailScreen omits CustomAppBar inside DesktopTopBarScope and keeps sort action', (tester) async {
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    await TvDetectionService.getInstance(forceTv: false);

    final fixture = testMultiServer(clients: [_FakeDetailClient()]);
    final hub = const MediaHub(
      id: 'recently_added',
      title: '最近添加',
      type: 'movie',
      items: [],
      serverId: 'server_1',
    );

    Widget buildHarness({required bool hasTopBar}) {
      return ChangeNotifierProvider<MultiServerProvider>.value(
        value: fixture.provider,
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
            home: DesktopTopBarScope(
              hasTopBar: hasTopBar,
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => HubDetailScreen(hub: hub, loadItems: () async => const []),
                ),
              ),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildHarness(hasTopBar: true));
    await tester.pumpAndSettle();

    expect(find.byType(CustomAppBar), findsNothing);
    expect(find.byType(AppBarBackButton), findsNothing);
    expect(find.byIcon(Symbols.swap_vert_rounded), findsOneWidget);

    await tester.pumpWidget(buildHarness(hasTopBar: false));
    await tester.pumpAndSettle();

    expect(find.byType(CustomAppBar), findsOneWidget);
    expect(find.text('最近添加'), findsOneWidget);
  });

  testWidgets(
    'ActorMediaScreen, StoragePreviewScreen, and buildTvAdminBlockedScaffold hide inner AppBar inside DesktopTopBarScope',
    (tester) async {
      PlatformDetector.debugSetIsDesktopOSOverride(true);
      SettingsService.resetForTesting();
      await SettingsService.getInstance();
      await TvDetectionService.getInstance(forceTv: false);
      CredentialVault.resetKeyForTesting();

      final fixture = testMultiServer(clients: [_FakeDetailClient()]);
      await tester.pumpWidget(
        ChangeNotifierProvider<MultiServerProvider>.value(
          value: fixture.provider,
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
              home: const DesktopTopBarScope(
                hasTopBar: true,
                child: ActorMediaScreen(
                  actorName: '测试演员',
                  personId: 'p1',
                  serverId: 'server_1',
                  backend: MediaBackend.plex,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomAppBar), findsNothing);
      expect(find.byType(AppBarBackButton), findsNothing);

      const mount = StorageMount(id: 'm1', kind: StorageKind.quark, displayName: '夸克测试');
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final registry = MountRegistry(db);
      final mounts = _PreviewMountManager(registry);
      addTearDown(() async {
        await mounts.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        Provider<MountManager>.value(
          value: mounts,
          child: MaterialApp(
            theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
            home: DesktopTopBarScope(
              hasTopBar: true,
              child: StoragePreviewScreen(
                mount: mount,
                entry: StorageEntry(path: '/Movies/Film.mkv', name: 'Film.mkv', isDirectory: false, size: 1024),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(AppBarBackButton), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
          home: DesktopTopBarScope(
            hasTopBar: true,
            child: Builder(builder: (context) => buildTvAdminBlockedScaffold(context, '刮削设置')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);
    },
  );

  testWidgets('DesktopTopBar displays parent / child breadcrumb for sub-routes and hides slash when equal', (
    tester,
  ) async {
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    await TvDetectionService.getInstance(forceTv: false);

    final remote = _FakeCompanionRemoteProvider(false);
    addTearDown(remote.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<CompanionRemoteProvider>.value(
        value: remote,
        child: MaterialApp(
          theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
          home: Scaffold(
            body: DesktopTopBar(
              title: '最近添加',
              parentTitle: '发现首页',
              showBack: true,
              onBack: () {},
              onOpenSearch: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Symbols.arrow_back_rounded), findsOneWidget);
    expect(find.text('发现首页'), findsOneWidget);
    expect(find.text('/'), findsOneWidget);
    expect(find.text('最近添加'), findsOneWidget);

    await tester.pumpWidget(
      ChangeNotifierProvider<CompanionRemoteProvider>.value(
        value: remote,
        child: MaterialApp(
          theme: monoTheme(MonoPalette.oled).copyWith(platform: TargetPlatform.windows),
          home: Scaffold(
            body: DesktopTopBar(
              title: '发现首页',
              parentTitle: '发现首页',
              showBack: true,
              onBack: () {},
              onOpenSearch: () {},
              onRefresh: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('/'), findsNothing);
    expect(find.text('发现首页'), findsOneWidget);
  });
}
