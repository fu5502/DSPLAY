import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/library/library_repository.dart';
import 'package:dsplay/library/library_scan_service.dart';
import 'package:dsplay/library/library_scanner.dart';
import 'package:dsplay/screens/storage/mount_edit_screen.dart';
import 'package:dsplay/screens/storage/mounts_screen.dart';
import 'package:dsplay/screens/storage/quark_mode_picker.dart';
import 'package:dsplay/screens/storage/quark_qr_login_dialog.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/storage/drivers/oauth_drive_grant.dart';
import 'package:dsplay/storage/drivers/quark_pc_session.dart';
import 'package:dsplay/storage/drivers/quark_storage_driver.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/storage/storage_driver.dart';
import 'package:dsplay/storage/storage_mount.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/theme/mono_tokens.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/prefs.dart';

class _ClosingRaceDriver implements StorageDriver {
  _ClosingRaceDriver({this.checkGate});

  final Future<void>? checkGate;
  bool _closed = false;

  @override
  StorageKind get kind => StorageKind.quark;

  @override
  Future<void> check() async {
    await (checkGate ?? Future<void>.delayed(Duration.zero));
    if (_closed) throw StateError('Client is closed');
  }

  @override
  Future<List<StorageEntry>> list(String path, {StorageEntry? parent}) async {
    await Future<void>.delayed(Duration.zero);
    if (_closed) throw StateError('Client is closed');
    return const [];
  }

  @override
  Future<StorageEntry> stat(String path) async => StorageEntry(path: path, name: path, isDirectory: true);

  @override
  Stream<List<int>> openRead(StorageEntry entry, {int start = 0, int? end}) => const Stream.empty();

  @override
  Future<void> close() async {
    _closed = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
  });

  testWidgets('MountsScreen shows only add in the toolbar when populated and no actions when empty', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      const StorageMount(
        id: 'm1',
        kind: StorageKind.local,
        displayName: 'Local Movies',
        config: {MountKeys.rootPath: '/movies'},
      ),
    );
    await registry.upsert(
      const StorageMount(id: 'member:remote-disk', kind: StorageKind.local, displayName: 'Other computer'),
    );
    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Local Movies'), findsOneWidget);
    expect(find.text('Other computer'), findsNothing);
    expect(find.text(t.storage.scrapeStart), findsNothing);
    expect(find.text(t.storage.scrapeTitle), findsNothing);
    final appBarRect = tester.getRect(find.byType(AppBar));
    expect(appBarRect.left, 0);
    expect(appBarRect.width, 1280);
    final cardRect = tester.getRect(find.byType(Card).first);
    expect(cardRect.width, lessThanOrEqualTo(storageContentMaxWidth));
    final toolbarButtons = find.descendant(of: find.byType(AppBar), matching: find.byType(IconButton));
    expect(toolbarButtons, findsOneWidget);
    if (Platform.isWindows) {
      expect(appBarRect.right - tester.getRect(toolbarButtons).right, 12);
    }
    expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip(t.storage.addMount)), findsOneWidget);
    expect(find.text(t.storage.addMount), findsNothing);
    await registry.remove('m1');
    await tester.pumpAndSettle();
    expect(find.text(t.storage.emptyTitle), findsOneWidget);
    expect(find.text(t.storage.addMount), findsOneWidget);
    expect(find.byTooltip(t.storage.addMount), findsNothing);
    expect(toolbarButtons, findsNothing);

    // Unmount MountsScreen and drain Drift's StreamQueryStore close timer before closing db.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('changing WebDAV fallback routes keeps the source and changing its primary creates a new one', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      const StorageMount(
        id: 'original',
        kind: StorageKind.webdav,
        displayName: 'Test DAV',
        config: {MountKeys.baseUrl: 'https://nas.test/dav', MountKeys.username: 'alice'},
      ),
    );
    final manager = MountManager(registry, driverFactory: (_, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: manager);
    addTearDown(() async {
      scans.dispose();
      await manager.dispose();
      await db.close();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: manager),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> edit(String label, String text) async {
      await tester.tap(find.text('Test DAV'));
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == label);
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      final save = find.text(t.storage.testAndSave);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(MountEditScreen), findsNothing);
    }

    await edit(t.storage.fallbackUrl, 'https://one.test/dav\nhttps://two.test/dav');
    final same = (await registry.list()).single;
    expect(same.id, 'original');
    expect(same.fallbackAddresses, ['https://one.test/dav', 'https://two.test/dav']);
    await edit(t.storage.url, 'https://other.test/dav');
    final sources = await registry.list();
    expect(sources, hasLength(2));
    expect(
      sources.map((m) => m.configString(MountKeys.baseUrl)),
      unorderedEquals(['https://nas.test/dav', 'https://other.test/dav']),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Quark defaults to FN on desktop, switches to PC client, and requires re-login for legacy web mounts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final manager = MountManager(
      MountRegistry(db),
      driverFactory: (_, {bool useFallback = false}) => _ClosingRaceDriver(),
    );
    addTearDown(() async {
      await manager.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      Provider<MountManager>.value(
        value: manager,
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountEditScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();

    expect(find.text('飞牛 FN 授权'), findsOneWidget);
    expect(find.text(t.storage.quarkModePc), findsOneWidget);
    expect(find.text(t.storage.quarkModeWeb), findsNothing);
    // Desktop Quark defaults to FN WebView OAuth (no DSPLAY login required).
    expect(find.text('需要先登录 DSPLAY 账号'), findsNothing);
    expect(find.text('授权登录'), findsOneWidget);

    await tester.tap(find.text(t.storage.quarkModePc));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.quarkScan), findsOneWidget);
    expect(find.text('授权登录'), findsNothing);

    await tester.tap(find.text('飞牛 FN 授权'));
    await tester.pumpAndSettle();
    expect(find.text('需要先登录 DSPLAY 账号'), findsNothing);
    expect(find.text('授权登录'), findsOneWidget);

    const legacyWebMount = StorageMount(
      id: 'quark',
      kind: StorageKind.quark,
      displayName: 'Quark',
      config: {MountKeys.quarkMode: 'web'},
      secrets: {MountKeys.secretCookie: '__pus=test-cookie'},
    );
    await tester.pumpWidget(
      Provider<MountManager>.value(
        value: manager,
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountEditScreen(key: ValueKey('legacy-web'), mount: legacyWebMount),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.storage.quarkSignedOut), findsOneWidget);
    expect(find.text('网页版已停用，请点击使用 PC 客户端重新扫码登录。'), findsOneWidget);
    await tester.tap(find.text(t.storage.testAndSave));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.quarkLoginRequired), findsOneWidget);
  });

  testWidgets('Quark shows a failed check in red in the mount list and the login editor', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    const mount = StorageMount(
      id: 'quark',
      kind: StorageKind.quark,
      displayName: 'My drive',
      secrets: {MountKeys.secretCookie: '__pus=test'},
    );
    await registry.upsert(mount);
    final manager = MountManager(
      registry,
      driverFactory: (_, {bool useFallback = false}) =>
          throw const StorageException(StorageErrorKind.other, 'HTTP 500'),
    );
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: manager);
    addTearDown(() async {
      scans.dispose();
      await manager.dispose();
      await db.close();
    });

    await manager.probeAll(force: true);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: manager),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text(t.storage.statusProbeFailed);
    final labelContext = tester.element(label);
    final scheme = Theme.of(labelContext).colorScheme;
    expect(tester.widget<Text>(label).style?.color, maybeTokens(labelContext)?.danger ?? scheme.error);
    expect(find.text(t.storage.statusAuthExpired), findsNothing);
    await tester.tap(find.text('My drive'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(label).style?.color, scheme.error);
    expect(find.text(t.storage.quarkSignedIn), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('QuarkModePicker switches between FN and PC modes with keyboard focus', (tester) async {
    var mode = QuarkMode.pc;
    var fnSelected = true;
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) => QuarkModePicker(
                mode: mode,
                fnSelected: fnSelected,
                onSelectFn: () => setState(() => fnSelected = true),
                onChanged: (value) => setState(() {
                  mode = value;
                  fnSelected = false;
                }),
              ),
            ),
          ),
        ),
      ),
    );
    expect(fnSelected, isTrue);
    await tester.tap(find.text(t.storage.quarkModePc));
    await tester.pumpAndSettle();
    expect(fnSelected, isFalse);
    expect(mode, QuarkMode.pc);
    await tester.tap(find.text('飞牛 FN 授权'));
    await tester.pumpAndSettle();
    expect(fnSelected, isTrue);
  });

  testWidgets('saving a Quark mount from MountEditScreen does not close the newly created scan driver', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.addMount));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.storage.quarkModePc));
    await tester.pumpAndSettle();

    final editScrollable = find.descendant(of: find.byType(MountEditScreen), matching: find.byType(Scrollable)).first;
    final autoScan = find.widgetWithText(SwitchListTile, '自动增量扫描');
    await tester.scrollUntilVisible(autoScan, 150, scrollable: editScrollable);
    await Scrollable.ensureVisible(tester.element(autoScan), alignment: 0.4);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(autoScan).value, isFalse);
    await tester.tap(autoScan);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(autoScan).value, isTrue);
    await tester.scrollUntilVisible(find.text(t.storage.sectionAdvanced), 200, scrollable: editScrollable);
    await tester.tap(find.text(t.storage.sectionAdvanced));
    await tester.pumpAndSettle();

    final cookieField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == t.storage.quarkCookieManual,
    );
    final pcSession = QuarkPcSession(
      ticket: 'pc-ticket-12345',
      uid: '12345',
      nickname: 'Tester',
      device: const QuarkPcDevice(utdid: 'utdid-12345', machine: 'DESKTOP-TEST01'),
    ).serialize();
    await tester.scrollUntilVisible(cookieField, 200, scrollable: editScrollable);
    await tester.enterText(cookieField, pcSession);
    await tester.pump();

    await tester.tap(find.text(t.storage.testAndSave));
    await tester.pumpAndSettle();

    expect(find.byType(MountsScreen), findsOneWidget);
    expect(find.byType(MountEditScreen), findsNothing);

    final savedMounts = await registry.list();
    expect(savedMounts, hasLength(1));
    final savedMount = savedMounts.single;
    expect(savedMount.configString(MountKeys.quarkMode), 'pc');
    expect(savedMount.secret('verifiedAccountUid'), '12345');
    expect(savedMount.configBool(MountKeys.autoIncrementalScan), isTrue);
    expect(savedMount.config.containsKey('playbackAcceleration'), isFalse);
    expect(savedMount.config.containsKey('downloadConnections'), isFalse);
    expect(savedMount.config.containsKey('downloadChunkMiB'), isFalse);
    expect(scans.statusOf(savedMount.id).error, isNull);
    expect(find.textContaining('Client is closed'), findsNothing);
    expect(mounts.statusOf(savedMount.id), MountOnlineStatus.onlinePrimary);

    // Unmount MountsScreen and drain Drift's StreamQueryStore close timer before closing db.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Quark mount edit screen hides playback acceleration and download performance controls', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.addMount));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.storage.quarkModePc));
    await tester.pumpAndSettle();

    final editScrollable = find.descendant(of: find.byType(MountEditScreen), matching: find.byType(Scrollable)).first;
    expect(find.text(t.storage.quarkPlaybackAcceleration), findsNothing);
    expect(find.text(t.storage.quarkDownloadPerformance), findsNothing);
    expect(find.text(t.settings.downloadConnections), findsNothing);
    expect(find.text(t.settings.downloadChunkSize), findsNothing);

    await tester.scrollUntilVisible(find.widgetWithText(SwitchListTile, '自动增量扫描'), 150, scrollable: editScrollable);
    expect(find.widgetWithText(SwitchListTile, '自动增量扫描'), findsOneWidget);
    expect(find.text(t.storage.quarkPlaybackAcceleration), findsNothing);
    expect(find.text(t.storage.quarkDownloadPerformance), findsNothing);
    expect(find.text(t.settings.downloadConnections), findsNothing);
    expect(find.text(t.settings.downloadChunkSize), findsNothing);

    await tester.scrollUntilVisible(find.text(t.storage.sectionAdvanced), 200, scrollable: editScrollable);
    expect(find.text(t.storage.quarkPlaybackAcceleration), findsNothing);
    expect(find.text(t.storage.quarkDownloadPerformance), findsNothing);
    expect(find.text(t.settings.downloadConnections), findsNothing);
    expect(find.text(t.settings.downloadChunkSize), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('A full scan from the mount menu preserves files, titles and watch states after an empty listing', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      const StorageMount(
        id: 'm1',
        kind: StorageKind.local,
        displayName: 'Local Movies',
        config: {MountKeys.rootPath: '/nonexistent-rebuild-test'},
      ),
    );
    final item = await db
        .into(db.libraryItems)
        .insert(
          LibraryItemsCompanion.insert(
            kind: 'movie',
            libraryType: 'movie',
            title: 'Old Movie',
            sortTitle: 'old movie',
            addedAt: 1,
            updatedAt: 1,
          ),
        );
    final library = LibraryRepository(db);
    final file = await library.upsertFile(mountId: 'm1', path: '/Old Movie.mkv', role: 'video', scanId: 1);
    await library.assignFile(file, item);
    await db
        .into(db.workWatchStates)
        .insert(
          WorkWatchStatesCompanion.insert(
            stateKey: 'local:movie:tmdb:1',
            source: 'local',
            kind: 'movie',
            provider: 'tmdb',
            externalId: '1',
            watched: const Value(true),
            updatedAt: 1,
          ),
        );

    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.storage.fullUpdate).last);
    await tester.pumpAndSettle();
    expect(find.text(t.storage.fullUpdateMessage), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, t.storage.fullUpdate));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final remainingItems = await db.select(db.libraryItems).get();
    final remainingMounts = await registry.list();
    final remainingWatchStates = await db.select(db.workWatchStates).get();
    expect(remainingItems.single.id, item);
    expect((await db.select(db.libraryFiles).getSingle()).id, file);
    expect(remainingMounts, hasLength(1));
    expect(remainingWatchStates, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('MountEditScreen returns to storage kind picker on system back and AppBar back from step 2', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.addMount));
    await tester.pumpAndSettle();
    expect(find.byType(MountEditScreen), findsOneWidget);
    expect(find.text(t.storage.kind.webdav), findsOneWidget);

    await tester.tap(find.text(t.storage.kind.webdav));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.testAndSave), findsOneWidget);

    // First system back in step 2 returns to the storage type picker.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MountEditScreen), findsOneWidget);
    expect(find.text(t.storage.kind.webdav), findsOneWidget);
    expect(find.text(t.storage.testAndSave), findsNothing);

    // Step-2 AppBar back arrow also returns to the storage type picker.
    await tester.tap(find.text(t.storage.kind.webdav));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.testAndSave), findsOneWidget);
    await tester.tap(find.byTooltip(t.common.back));
    await tester.pumpAndSettle();
    expect(find.byType(MountEditScreen), findsOneWidget);
    expect(find.text(t.storage.kind.webdav), findsOneWidget);

    // System back from step 1 pops MountEditScreen back to MountsScreen.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MountEditScreen), findsNothing);
    expect(find.byType(MountsScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Back during an existing mount save keeps the editor until it returns to the list once', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      const StorageMount(
        id: 'movies',
        kind: StorageKind.local,
        displayName: 'Movies',
        config: {MountKeys.rootPath: '/movies'},
      ),
    );
    final gate = Completer<void>();
    final mounts = MountManager(
      registry,
      driverFactory: (_, {bool useFallback = false}) => _ClosingRaceDriver(checkGate: gate.future),
    );
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            navigatorKey: navigator,
            theme: monoTheme(MonoPalette.dark),
            home: const Scaffold(body: Text('home')),
          ),
        ),
      ),
    );
    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const MountsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.storage.testAndSave));
    await tester.pump();
    final editor = ModalRoute.of(tester.element(find.byType(MountEditScreen)))!;
    expect(find.text(t.storage.connecting), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 16));
    expect(editor.isCurrent, isTrue);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Movies'), findsOneWidget);
    expect(find.byType(MountEditScreen), findsNothing);
    expect(navigator.currentState!.canPop(), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Quark QR scan rejects duplicate UID immediately and allows distinct UIDs', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      StorageMount(
        id: 'quark_uid-1',
        kind: StorageKind.quark,
        displayName: '我的夸克',
        config: const {MountKeys.quarkMode: 'pc'},
        secrets: {
          'verifiedAccountUid': 'uid-1',
          MountKeys.secretCookie: QuarkPcSession(
            ticket: 'ticket-1',
            uid: 'uid-1',
            nickname: 'User1',
            device: const QuarkPcDevice(utdid: 'utdid-1', machine: 'DESKTOP-1'),
          ).serialize(),
        },
      ),
    );
    await registry.upsert(
      const StorageMount(
        id: 'member:range-2',
        kind: StorageKind.quark,
        displayName: '同步夸克',
        config: {MountKeys.quarkMode: 'pc', 'linkedQuarkUid': 'uid-2'},
      ),
    );
    final mounts = MountManager(registry, driverFactory: (_, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      debugQuarkQrLoginOverride = null;
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountEditScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.storage.quarkModePc));
    await tester.pumpAndSettle();

    // Duplicate against local mount.
    debugQuarkQrLoginOverride = (_, {QuarkMode mode = QuarkMode.pc, QuarkPcDevice? device}) async => QuarkPcSession(
      ticket: 'ticket-dup-1',
      uid: 'uid-1',
      nickname: 'User1',
      device: const QuarkPcDevice(utdid: 'utdid-1', machine: 'DESKTOP-1'),
    ).serialize();
    await tester.tap(find.text(t.storage.quarkScan));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.duplicateMount(name: '我的夸克')), findsOneWidget);
    expect(find.text(t.storage.quarkSignedOut), findsOneWidget);
    expect(find.text(t.storage.quarkSignedIn), findsNothing);

    // Duplicate against synced member mount.
    debugQuarkQrLoginOverride = (_, {QuarkMode mode = QuarkMode.pc, QuarkPcDevice? device}) async => QuarkPcSession(
      ticket: 'ticket-dup-2',
      uid: 'uid-2',
      nickname: 'User2',
      device: const QuarkPcDevice(utdid: 'utdid-2', machine: 'DESKTOP-2'),
    ).serialize();
    await tester.tap(find.text(t.storage.quarkScan));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.duplicateMount(name: '同步夸克')), findsOneWidget);
    expect(find.text(t.storage.quarkSignedOut), findsOneWidget);

    // Distinct UID succeeds and can be saved.
    debugQuarkQrLoginOverride = (_, {QuarkMode mode = QuarkMode.pc, QuarkPcDevice? device}) async => QuarkPcSession(
      ticket: 'ticket-3',
      uid: 'uid-3',
      nickname: 'User3',
      device: const QuarkPcDevice(utdid: 'utdid-3', machine: 'DESKTOP-3'),
    ).serialize();
    await tester.tap(find.text(t.storage.quarkScan));
    await tester.pumpAndSettle();
    expect(find.text(t.storage.quarkSignedIn), findsOneWidget);
    await tester.tap(find.text(t.storage.testAndSave));
    await tester.pumpAndSettle();

    final list = await registry.list();
    expect(list.where((m) => m.kind == StorageKind.quark), hasLength(3));
    expect(list.any((m) => m.secret('verifiedAccountUid') == 'uid-3'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Editing Quark mount rejects mismatched QR UID and invalid manual cookie', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    final originalCookie = QuarkPcSession(
      ticket: 'ticket-orig',
      uid: 'uid-orig',
      nickname: 'Orig',
      device: const QuarkPcDevice(utdid: 'utdid-orig', machine: 'DESKTOP-ORIG'),
    ).serialize();
    final mount = StorageMount(
      id: 'quark_uid-orig',
      kind: StorageKind.quark,
      displayName: '原夸克',
      config: const {MountKeys.quarkMode: 'pc'},
      secrets: {'verifiedAccountUid': 'uid-orig', MountKeys.secretCookie: originalCookie},
    );
    await registry.upsert(mount);
    final mounts = MountManager(registry, driverFactory: (_, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      debugQuarkQrLoginOverride = null;
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: MountEditScreen(mount: mount),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    debugQuarkQrLoginOverride = (_, {QuarkMode mode = QuarkMode.pc, QuarkPcDevice? device}) async => QuarkPcSession(
      ticket: 'ticket-other',
      uid: 'uid-other',
      nickname: 'Other',
      device: const QuarkPcDevice(utdid: 'utdid-other', machine: 'DESKTOP-OTHER'),
    ).serialize();
    await tester.tap(find.text(t.storage.quarkRescan));
    await tester.pumpAndSettle();

    expect(find.text('当前扫码的夸克账号与这个挂载不一致，请使用原网盘账号。'), findsOneWidget);
    final persisted = (await registry.get('quark_uid-orig'))!;
    expect(persisted.secret(MountKeys.secretCookie), originalCookie);

    final editScrollable = find.descendant(of: find.byType(MountEditScreen), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text(t.storage.sectionAdvanced), 200, scrollable: editScrollable);
    await tester.tap(find.text(t.storage.sectionAdvanced));
    await tester.pumpAndSettle();
    final cookieField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == t.storage.quarkCookieManual,
    );
    await tester.scrollUntilVisible(cookieField, 200, scrollable: editScrollable);
    await tester.enterText(cookieField, '__pus=legacy-web-cookie');
    await tester.pump();
    await tester.tap(find.text(t.storage.testAndSave));
    await tester.pumpAndSettle();
    expect(find.text('请输入有效的夸克 PC 会话凭据或使用扫码登录。'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('MountsScreen displays disabled notice for legacy web-mode Quark mounts', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      const StorageMount(
        id: 'legacy-web',
        kind: StorageKind.quark,
        displayName: '旧网页夸克',
        config: {MountKeys.quarkMode: 'web'},
        secrets: {MountKeys.secretCookie: '__pus=old-web'},
      ),
    );
    final mounts = MountManager(registry, driverFactory: (_, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('网页版已停用，请点击使用 PC 客户端重新扫码登录'), findsOneWidget);
    expect(find.text(t.storage.quarkAccountLoading), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('MountsScreen renders OAuth VIP/capacity, expiry time, manual token refresh, and expired badge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    var rotated = false;
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);

    final fnGrant = OAuthDriveGrant(
      provider: 'quark-fn',
      subject: 'fn-sub',
      label: '老傅',
      accessToken: 'acc-fn-1',
      refreshToken: 'ref-fn-1',
      expiresAt: nowUnix + 7200,
      fnClientId: 'fn-client',
      fnSignKey: 'fn-sign',
    );
    await registry.upsert(
      StorageMount(
        id: 'quark_fn_fn-sub',
        kind: StorageKind.oauthDrive,
        displayName: '夸克 · 飞牛 FN',
        config: const {
          MountKeys.driveProvider: 'quark-fn',
          MountKeys.driveAccount: 'fn-sub',
          MountKeys.driveAccountLabel: '老傅',
          MountKeys.driveRoot: 'root',
        },
        secrets: {MountKeys.secretOAuthGrant: fnGrant.toJsonString()},
      ),
    );

    final expiredNoRefreshGrant = OAuthDriveGrant(
      provider: 'onedrive-personal',
      subject: 'od-expired',
      label: 'Expired OD',
      accessToken: 'acc-od-old',
      refreshToken: '',
      expiresAt: nowUnix - 120,
    );
    await registry.upsert(
      StorageMount(
        id: 'drive_onedrive_od-expired',
        kind: StorageKind.oauthDrive,
        displayName: '我的 OneDrive',
        config: const {
          MountKeys.driveProvider: 'onedrive-personal',
          MountKeys.driveAccount: 'od-expired',
          MountKeys.driveAccountLabel: 'Expired OD',
          MountKeys.driveRoot: 'root',
        },
        secrets: {MountKeys.secretOAuthGrant: expiredNoRefreshGrant.toJsonString()},
      ),
    );

    const utf8Json = {'content-type': 'application/json; charset=utf-8'};
    final mounts = MountManager(
      registry,
      driveHttpClientFactory: () => MockClient((req) async {
        if (req.url.toString() == 'https://oauth.fnnas.com/api/v1/oauth/refreshToken') {
          rotated = true;
          return http.Response(
            jsonEncode({
              'code': 0,
              'data': {
                'tokenInfo': {'accessToken': 'acc-fn-2', 'refreshToken': 'ref-fn-2', 'expiresIn': 86400 * 5},
              },
            }),
            200,
            headers: utf8Json,
          );
        }
        if (req.url.path == '/open/v1/user/info') {
          return http.Response(
            jsonEncode({
              'data': {
                'user_id': 'fn-sub',
                'nickname': '老傅',
                'vip_type': 'SUPER_VIP',
                'use_capacity': 1024 * 1024 * 1024 * 1024,
                'total_capacity': 6 * 1024 * 1024 * 1024 * 1024,
              },
            }),
            200,
            headers: utf8Json,
          );
        }
        return http.Response(jsonEncode({'error': 'unexpected'}), 500, headers: utf8Json);
      }),
    );
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Deduplicated subtitle: "夸克 · 飞牛 FN" appears once as title, not duplicated.
    expect(find.text('夸克 · 飞牛 FN'), findsOneWidget);
    // VIP & capacity rendered from DriveAccountLoader.
    expect(find.text(t.storage.quarkMemberSuperVip), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // Token expiry line shown for quark-fn.
    expect(find.textContaining('令牌有效至'), findsOneWidget);
    // Expired token without refreshToken shows expired warning + red authExpired badge.
    expect(find.textContaining('令牌已过期'), findsOneWidget);
    expect(find.text(t.storage.statusAuthExpired), findsOneWidget);
    expect(mounts.isMountOnline('drive_onedrive_od-expired'), isFalse);

    // Expired OneDrive mount without refresh_token has no refresh menu item.
    Finder menuForCard(String titleText) => find.descendant(
      of: find.ancestor(of: find.text(titleText), matching: find.byType(Card)),
      matching: find.byTooltip(t.common.options),
    );
    await tester.tap(menuForCard('我的 OneDrive'));
    await tester.pumpAndSettle();
    expect(find.text('刷新令牌'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Quark FN mount with refresh_token has "刷新令牌" in its popup menu and updates grant on click.
    await tester.tap(menuForCard('夸克 · 飞牛 FN'));
    await tester.pumpAndSettle();
    expect(find.text('刷新令牌'), findsOneWidget);
    await tester.tap(find.text('刷新令牌'));
    await tester.pumpAndSettle();

    expect(rotated, isTrue);
    expect(find.textContaining('令牌已刷新'), findsOneWidget);
    final persisted = await registry.get('quark_fn_fn-sub');
    final nextGrant = OAuthDriveGrant.tryParseJson(persisted?.secret(MountKeys.secretOAuthGrant));
    expect(nextGrant?.accessToken, 'acc-fn-2');
    expect(nextGrant?.refreshToken, 'ref-fn-2');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('OAuth token expiry line uses green/amber/red semantic colors and muted scan line', (tester) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);

    await registry.upsert(
      StorageMount(
        id: 'm-ok',
        kind: StorageKind.oauthDrive,
        displayName: '有效挂载',
        config: const {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: 'u-ok'},
        secrets: {
          MountKeys.secretOAuthGrant: OAuthDriveGrant(
            provider: 'quark-fn',
            subject: 'u-ok',
            label: 'Valid',
            accessToken: 'acc-ok',
            refreshToken: 'ref-ok',
            issuedAt: nowUnix,
            expiresAt: nowUnix + 6 * 86400 + 3600,
            fnClientId: 'fn-c',
            fnSignKey: 'fn-k',
          ).toJsonString(),
        },
      ),
    );
    await registry.upsert(
      StorageMount(
        id: 'm-warn',
        kind: StorageKind.oauthDrive,
        displayName: '即将过期挂载',
        config: const {MountKeys.driveProvider: 'aliyun', MountKeys.driveAccount: 'u-warn'},
        secrets: {
          MountKeys.secretOAuthGrant: OAuthDriveGrant(
            provider: 'aliyun',
            subject: 'u-warn',
            label: 'Warn',
            accessToken: 'acc-warn',
            refreshToken: '',
            issuedAt: nowUnix - 6900,
            expiresAt: nowUnix + 330,
            space: 'drv',
          ).toJsonString(),
        },
      ),
    );
    await registry.upsert(
      StorageMount(
        id: 'm-exp',
        kind: StorageKind.oauthDrive,
        displayName: '已过期挂载',
        config: const {MountKeys.driveProvider: '115', MountKeys.driveAccount: 'u-exp'},
        secrets: {
          MountKeys.secretOAuthGrant: OAuthDriveGrant(
            provider: '115',
            subject: 'u-exp',
            label: 'Exp',
            accessToken: 'acc-exp',
            refreshToken: '',
            expiresAt: nowUnix - 120,
          ).toJsonString(),
        },
      ),
    );

    const utf8Json = {'content-type': 'application/json; charset=utf-8'};
    final mounts = MountManager(
      registry,
      driveHttpClientFactory: () => MockClient((req) async {
        switch (req.url.path) {
          case '/open/v1/user/info':
            return http.Response(
              jsonEncode({
                'data': {'user_id': 'u-ok'},
              }),
              200,
              headers: utf8Json,
            );
          case '/open/v1/file/list':
            return http.Response(
              jsonEncode({
                'data': {'file_list': [], 'last_page': true},
              }),
              200,
              headers: utf8Json,
            );
          case '/adrive/v1.0/user/getSpaceInfo':
            return http.Response(
              jsonEncode({
                'personal_space_info': {'used_size': 10, 'total_size': 100},
              }),
              200,
              headers: utf8Json,
            );
          case '/business/v1.0/user/getVipInfo':
            return http.Response(jsonEncode({'identity': 'member', 'expire': 0}), 200, headers: utf8Json);
          case '/adrive/v1.0/openFile/list':
            return http.Response(jsonEncode({'items': []}), 200, headers: utf8Json);
          default:
            return http.Response('{}', 200, headers: utf8Json);
        }
      }),
    );
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final okText = tester.widget<Text>(find.textContaining('剩余 6 天'));
    expect(okText.style?.color, const Color(0xFF4ADE80));

    final warnText = tester.widget<Text>(find.textContaining('剩余 5 分钟'));
    expect(warnText.style?.color, const Color(0xFFFBBF24));

    final expText = tester.widget<Text>(find.textContaining('令牌已过期'));
    expect(expText.style?.color, const Color(0xFFF87171));

    final scanText = tester.widget<Text>(find.text(t.storage.scanNever).first);
    expect(scanText.style?.color, MonoPalette.dark.textMuted);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Desktop mount cards show incremental scan only on Quark PC and confirm before full scan', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);

    await registry.upsert(
      const StorageMount(
        id: 'm-quark-pc',
        kind: StorageKind.quark,
        displayName: '夸克 PC',
        config: {MountKeys.quarkMode: 'pc'},
        secrets: {MountKeys.secretCookie: 'k=v'},
      ),
    );
    await registry.upsert(
      StorageMount(
        id: 'm-aliyun',
        kind: StorageKind.oauthDrive,
        displayName: '阿里云盘',
        config: const {MountKeys.driveProvider: 'aliyun', MountKeys.driveAccount: 'u1'},
        secrets: {
          MountKeys.secretOAuthGrant: OAuthDriveGrant(
            provider: 'aliyun',
            subject: 'u1',
            label: 'Ali',
            accessToken: 'acc',
            refreshToken: 'ref',
            issuedAt: nowUnix,
            expiresAt: nowUnix + 86400,
            space: 'drv',
          ).toJsonString(),
        },
      ),
    );
    await registry.upsert(
      const StorageMount(
        id: 'm-local',
        kind: StorageKind.local,
        displayName: '本地盘',
        config: {MountKeys.rootPath: '/movies'},
      ),
    );

    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: const Scaffold(body: MountsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Only Quark PC shows 增量扫描; all 3 mounts show 全盘扫描.
    expect(find.text('增量扫描'), findsOneWidget);
    expect(find.text(t.storage.fullUpdate), findsNWidgets(3));

    // Clicking 增量扫描 without baseline shows incrementalNeedsFull snackbar.
    await tester.tap(find.text('增量扫描'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(t.storage.incrementalNeedsFull), findsOneWidget);

    // Clicking 全盘扫描 on Aliyun mount opens confirmation dialog first.
    final aliyunCard = find.ancestor(of: find.text('阿里云盘'), matching: find.byType(Card)).first;
    final aliyunFullScanBtn = find.descendant(of: aliyunCard, matching: find.text(t.storage.fullUpdate));
    await tester.tap(aliyunFullScanBtn);
    await tester.pumpAndSettle();

    expect(find.text(t.storage.fullUpdateMessage), findsOneWidget);
    expect(find.text(t.storage.fullUpdateWarning), findsOneWidget);

    // Cancel aborts full scan.
    await tester.tap(find.text(t.common.cancel));
    await tester.pumpAndSettle();
    expect(scans.update, isNull);

    // Confirm starts full scan.
    await tester.tap(aliyunFullScanBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, t.storage.fullUpdate));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Mobile shows desktop-only read-only hint for synced 天翼云盘 mount', (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      StorageMount(
        id: 'drive_189_13800001890',
        kind: StorageKind.oauthDrive,
        displayName: '天翼云盘',
        config: const {MountKeys.driveProvider: '189', MountKeys.driveAccount: '13800001890'},
        secrets: {
          MountKeys.secretOAuthGrant: const OAuthDriveGrant(
            provider: '189',
            subject: '13800001890',
            label: '13800001890',
            accessToken: 'at',
            refreshToken: 'rt',
            sessionKey: 'sk',
            sessionSecret: 'ss',
            tokenSource: OAuthDriveGrant.tokenSourceDirect,
          ).toJsonString(),
        },
      ),
    );

    final mounts = MountManager(registry, driverFactory: (mount, {bool useFallback = false}) => _ClosingRaceDriver());
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: mounts);
    addTearDown(() async {
      scans.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: mounts),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
            home: const Scaffold(body: MountsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('天翼云盘仅支持在电脑端扫码挂载与管理'), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
