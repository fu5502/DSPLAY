import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:ttplay/connection/connection_registry.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/i18n/strings.g.dart';
import 'package:ttplay/media/media_library.dart';
import 'package:ttplay/profiles/active_profile_provider.dart';
import 'package:ttplay/profiles/plex_home_service.dart';
import 'package:ttplay/profiles/profile_connection_registry.dart';
import 'package:ttplay/profiles/profile_registry.dart';
import 'package:ttplay/providers/account_preferences_controller.dart';
import 'package:ttplay/providers/download_provider.dart';
import 'package:ttplay/providers/hidden_libraries_provider.dart';
import 'package:ttplay/providers/libraries_provider.dart';
import 'package:ttplay/providers/seerr_account_provider.dart';
import 'package:ttplay/providers/theme_provider.dart';
import 'package:ttplay/providers/trackers_provider.dart';
import 'package:ttplay/screens/settings/desktop_flat_settings_view.dart';
import 'package:ttplay/screens/settings/settings_screen.dart';
import 'package:ttplay/services/credential_vault.dart';
import 'package:ttplay/services/download_manager_service.dart';
import 'package:ttplay/services/download_storage_service.dart';
import 'package:ttplay/services/settings_service.dart' as app_settings;
import 'package:ttplay/services/storage_service.dart';
import 'package:ttplay/services/supporter/supporter_mode.dart';
import 'package:ttplay/services/supporter/supporter_service.dart';
import 'package:ttplay/theme/mono_theme.dart';
import 'package:ttplay/utils/platform_detector.dart';

import '../../test_helpers/io_fakes.dart';
import '../../test_helpers/prefs.dart';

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
    temporaryDirectory = await Directory.systemTemp.createTemp('plezy_desktop_flat_settings_test_');
    PathProviderPlatform.instance = FakePathProvider(temporaryDirectory);
    TvDetectionService.debugSetAppleTVOverride(false);
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    await app_settings.SettingsService.getInstance();
  });

  tearDown(() async {
    TvDetectionService.debugSetAppleTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    DownloadStorageService.resetForTesting();
    app_settings.SettingsService.resetForTesting();
    PathProviderPlatform.instance = originalPathProvider;
    if (temporaryDirectory.existsSync()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  testWidgets('renders single-stream desktop settings with sticky filter and 6 section anchors', (tester) async {
    final harness = await _pumpDesktopSettings(tester);
    addTearDown(() => harness.dispose(tester));

    expect(find.byType(DesktopFlatSettingsView), findsOneWidget);
    expect(find.widgetWithText(TextField, '过滤设置项…'), findsOneWidget);
    for (final anchor in const ['账号与同步', '播放与解码', '外观与常规', '刮削与元数据', '下载与互联', '控制与关于']) {
      expect(find.text(anchor), findsOneWidget, reason: 'missing anchor pill: $anchor');
    }
    expect(find.text('片源与服务器'), findsOneWidget);
    await tester.ensureVisible(find.text('片源挂载、外部服务器与 IPTV 源'));
    expect(find.text('片源挂载、外部服务器与 IPTV 源'), findsOneWidget);
  });

  testWidgets('filtering shows live match count and clearing restores sections', (tester) async {
    final harness = await _pumpDesktopSettings(tester);
    addTearDown(() => harness.dispose(tester));

    final filterField = find.widgetWithText(TextField, '过滤设置项…');
    await tester.enterText(filterField, '硬解');
    await tester.pumpAndSettle();

    expect(find.textContaining('找到 '), findsOneWidget);
    expect(find.text(t.settings.hardwareDecoding), findsOneWidget);
    expect(find.text('账号与工作区概览'), findsNothing);

    await tester.enterText(filterField, '');
    await tester.pumpAndSettle();

    expect(find.textContaining('找到 '), findsNothing);
    expect(find.text('账号与工作区概览'), findsOneWidget);
  });

  testWidgets('tapping whole-row toggle updates SettingsService', (tester) async {
    final harness = await _pumpDesktopSettings(tester);
    addTearDown(() => harness.dispose(tester));

    final before = app_settings.SettingsService.instance.read(app_settings.SettingsService.enableHardwareDecoding);

    final rowFinder = find.text(t.settings.hardwareDecoding);
    await tester.ensureVisible(rowFinder);
    await tester.pumpAndSettle();
    await tester.tap(rowFinder);
    await tester.pumpAndSettle();

    final after = app_settings.SettingsService.instance.read(app_settings.SettingsService.enableHardwareDecoding);
    expect(after, !before);
  });

  testWidgets('selecting inline theme pill updates ThemeProvider', (tester) async {
    final harness = await _pumpDesktopSettings(tester);
    addTearDown(() => harness.dispose(tester));

    final lightPill = find.text('清透浅色');
    await tester.ensureVisible(lightPill);
    await tester.pumpAndSettle();
    await tester.tap(lightPill);
    await tester.pumpAndSettle();

    expect(harness.theme.themeMode, app_settings.ThemeMode.light);
    expect(
      app_settings.SettingsService.instance.read(app_settings.SettingsService.themeMode),
      app_settings.ThemeMode.light,
    );
  });
}

Future<_DesktopSettingsHarness> _pumpDesktopSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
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
  addTearDown(supporter.dispose);
  final theme = ThemeProvider(supporter: supporter);
  final trackers = TrackersProvider(httpClientFactory: () => FakeHttpClient(HttpStatus.ok, const <int>[]));
  final seerr = SeerrAccountProvider();
  final accountPreferences = AccountPreferencesController();
  final settingsService = app_settings.SettingsService.instance;
  final storageService = DownloadStorageService.instance;
  await tester.runAsync(() => storageService.initialize(settingsService));
  final downloadManager = DownloadManagerService(
    database: database,
    storageService: _WritableDownloadStorage(),
    clientResolver: (_, {clientScopeId}) => null,
    downloadsSupportedOverride: false,
  )..recoveryFuture = Future<void>.value();
  final downloadProvider = DownloadProvider.forTesting(downloadManager: downloadManager, database: database);

  final harness = _DesktopSettingsHarness(
    database: database,
    plexHome: plexHome,
    activeProfile: activeProfile,
    libraries: libraries,
    hiddenLibraries: hiddenLibraries,
    theme: theme,
    trackers: trackers,
    seerr: seerr,
    downloadManager: downloadManager,
    downloadProvider: downloadProvider,
    accountPreferences: accountPreferences,
  );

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
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
          home: const SettingsScreen(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  return harness;
}

class _DesktopSettingsHarness {
  _DesktopSettingsHarness({
    required this.database,
    required this.plexHome,
    required this.activeProfile,
    required this.libraries,
    required this.hiddenLibraries,
    required this.theme,
    required this.trackers,
    required this.seerr,
    required this.downloadManager,
    required this.downloadProvider,
    required this.accountPreferences,
  });

  final AppDatabase database;
  final PlexHomeService plexHome;
  final ActiveProfileProvider activeProfile;
  final LibrariesProvider libraries;
  final HiddenLibrariesProvider hiddenLibraries;
  final ThemeProvider theme;
  final TrackersProvider trackers;
  final SeerrAccountProvider seerr;
  final DownloadManagerService downloadManager;
  final DownloadProvider downloadProvider;
  final AccountPreferencesController accountPreferences;

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    downloadProvider.dispose();
    downloadManager.dispose();
    libraries.dispose();
    hiddenLibraries.dispose();
    theme.dispose();
    trackers.dispose();
    seerr.dispose();
    activeProfile.dispose();
    accountPreferences.dispose();
    await plexHome.dispose();
    await database.close();
  }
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
