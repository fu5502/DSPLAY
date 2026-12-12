import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/library/deterministic_keys.dart';
import 'package:dsplay/library/library_repository.dart';
import 'package:dsplay/library/library_scan_service.dart';
import 'package:dsplay/library/library_scanner.dart';
import 'package:dsplay/library_cloud/cloud_api_client.dart';
import 'package:dsplay/library_cloud/cloud_projection_engine.dart';
import 'package:dsplay/screens/storage/drive_mount_settings_page.dart';
import 'package:dsplay/screens/storage/mount_edit_screen.dart';
import 'package:dsplay/screens/storage/mounts_screen.dart';
import 'package:dsplay/screens/storage/oauth_drive_auth_dialog.dart';
import 'package:dsplay/screens/storage/oauth_drive_form.dart';
import 'package:dsplay/screens/storage/oplist_webview_auth.dart';
import 'package:dsplay/screens/storage/pan189_qr_login_dialog.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/storage/drivers/oauth_drive_grant.dart';
import 'package:dsplay/storage/drivers/oplist_oauth.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/storage/oauth_drive_provider.dart';
import 'package:dsplay/storage/storage_mount.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/dsplay/dsplay_session_binder.dart';
import 'package:dsplay/utils/platform_detector.dart';

import '../test_helpers/prefs.dart';

class _Binder extends ChangeNotifier implements DSplaySessionBinder {
  _Binder(this.cloudApiClient);
  @override
  final CloudApiClient cloudApiClient;
  @override
  bool get isMediaLibraryV1Active => false;
  @override
  Future<CloudSyncResult?> syncCloudProjection({bool full = false, bool refreshConfig = false}) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Registry extends Fake implements MountRegistry {
  final List<StorageMount> existing = [];
  StorageMount? saved;
  @override
  Future<List<StorageMount>> list() async => [
    ...existing,
    if (saved != null && !existing.any((m) => m.id == saved!.id)) saved!,
  ];
  @override
  Future<StorageMount?> findDuplicate(StorageMount candidate, {String? ignoreId}) async {
    final targetKey = DeterministicKeys.canonicalSourceKey(candidate);
    if (targetKey == 'quark_pc_anonymous' || targetKey == 'quark:anonymous') return null;
    if (candidate.kind == StorageKind.oauthDrive &&
        (candidate.configString(MountKeys.driveAccount)?.trim().isEmpty ?? true)) {
      return null;
    }
    for (final m in await list()) {
      if (ignoreId != null && (m.id == ignoreId || m.configString('originalMountId') == ignoreId)) {
        continue;
      }
      if (DeterministicKeys.sameCanonicalSourceKey(DeterministicKeys.canonicalSourceKey(m), targetKey)) {
        return m;
      }
    }
    return null;
  }

  @override
  Future<void> saveUserEdit(StorageMount mount) async {
    saved = mount;
  }

  @override
  Stream<List<StorageMount>> watch() => Stream.value(saved == null ? existing : [...existing, saved!]);
}

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
  });

  tearDown(() {
    debugOAuthDriveUrlLauncher = null;
    debugOplistWebViewAuthRunner = null;
    debugPan189QrLoginOverride = null;
    debugOplistHttpClientFactory = null;
    TvDetectionService.debugSetAppleTVOverride(null);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('$platform shows one entry and a dedicated settings route per provider', (tester) async {
      tester.view.physicalSize = platform == TargetPlatform.android ? const Size(420, 840) : const Size(1200, 1050);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: platform),
          home: const MountEditScreen(),
        ),
      );
      await tester.pumpAndSettle();
      if (platform == TargetPlatform.android) {
        expect(find.text('天翼云盘'), findsNothing);
      }
      final expectedProviders = OAuthDriveProvider.values.where(
        (p) => p != OAuthDriveProvider.quarkFn && (platform != TargetPlatform.android || !p.isDesktopOnlyMount),
      );
      for (final provider in expectedProviders) {
        expect(find.text('授权网盘'), findsNothing);
        expect(find.text('飞牛 FN'), findsNothing);
        final row = find.text(provider.label);
        expect(row, findsOneWidget);
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        final form = find.byType(OAuthDriveForm);
        expect(tester.widget<OAuthDriveForm>(form).provider, provider);
        expect(ModalRoute.of(tester.element(form))?.settings.name, '/mounts/add/${provider.id}');
        expect(find.descendant(of: find.byType(AppBar), matching: find.text(provider.label)), findsOneWidget);
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.byType(QrImageView), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('a saved OAuth mount opens its original provider and selected directory', (tester) async {
    for (final provider in [OAuthDriveProvider.quarkFn, OAuthDriveProvider.pan123]) {
      final mount = StorageMount(
        id: 'saved',
        kind: StorageKind.oauthDrive,
        displayName: 'Movies',
        config: {
          'driveProvider': provider.id,
          'driveAccount': 'account',
          'driveRoot': 'node',
          'driveFolder': '/Movies',
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MountEditScreen(key: ValueKey(provider), mount: mount),
        ),
      );
      await tester.pumpAndSettle();
      final form = find.byType(OAuthDriveForm);
      expect(tester.widget<OAuthDriveForm>(form).provider, provider);
      expect(tester.widget<OAuthDriveForm>(form).mount, mount);
      await tester.ensureVisible(find.text('/Movies'));
      expect(find.text('/Movies'), findsOneWidget);
    }
  });

  testWidgets('Desktop Quark defaults to FN WebView auth, picks multi-scan folders, and saves colon-free ID', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    var runnerCalls = 0;
    debugOplistWebViewAuthRunner = (context, {required provider, expectedAccountId, forceFreshSession = false}) async {
      runnerCalls++;
      expect(provider, OAuthDriveProvider.quarkFn);
      return OAuthDriveGrant(
        provider: 'quark-fn',
        subject: 'fn-sub-1',
        label: 'My drive',
        accessToken: 'fn-access',
        refreshToken: 'fn-refresh',
        expiresAt: nowUnix,
        fnClientId: 'fn-client',
        fnSignKey: 'fn-sign-key',
      );
    };

    final driveHttp = MockClient((req) async {
      if (req.url.host == 'open-api-drive.quark.cn' && req.url.path == '/open/v1/file/list') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final parentFid = body['parent_fid'];
        return http.Response(
          jsonEncode({
            'data': {
              'file_list': [
                if (parentFid == '0') {'fid': 'folder-reference', 'filename': 'Movies', 'file_type': '0'},
              ],
              'last_page': true,
            },
          }),
          200,
        );
      }
      throw StateError('Unexpected drive HTTP call: ${req.url}');
    });

    final registry = _Registry();
    final manager = MountManager(registry, driveHttpClientFactory: () => driveHttp);
    addTearDown(manager.dispose);

    await tester.pumpWidget(
      Provider<MountManager>.value(
        value: manager,
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MountEditScreen())),
                  child: const Text('Open mounts'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open mounts'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(t.storage.kind.quark));
    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();

    expect(find.text('飞牛 FN 授权'), findsOneWidget);
    expect(find.text(t.storage.quarkModePc), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    // Unified UX: no standalone mount root picker card.
    expect(find.text('挂载目录'), findsNothing);

    await tester.ensureVisible(find.text('授权登录'));
    await tester.tap(find.text('授权登录'));
    await tester.pumpAndSettle();

    expect(runnerCalls, 1);
    expect(find.text('My drive'), findsOneWidget);
    // Closing before clicking save must leave nothing saved.
    expect(registry.saved, isNull);

    await tester.ensureVisible(find.text(t.storage.addScanFolder));
    await tester.tap(find.text(t.storage.addScanFolder));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Movies'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pumpAndSettle();
    expect(find.text('/Movies'), findsOneWidget);

    await tester.ensureVisible(find.text(t.storage.testAndSave));
    await tester.tap(find.text(t.storage.testAndSave));
    await tester.pumpAndSettle();
    expect(find.text('Open mounts'), findsOneWidget);
    expect(find.byType(MountEditScreen), findsNothing);
    expect(registry.saved!.id, 'quark_fn_fn-sub-1');
    expect(registry.saved!.id, isNot(contains(':')));
    expect(registry.saved!.configString(MountKeys.driveProvider), 'quark-fn');
    expect(registry.saved!.configString(MountKeys.driveAccount), 'fn-sub-1');
    expect(registry.saved!.configString(MountKeys.driveRoot), 'root');
    expect(registry.saved!.configString(MountKeys.driveFolder), '/');
    expect(registry.saved!.configStringList(MountKeys.includePaths), ['/Movies']);
    final savedGrant = OAuthDriveGrant.tryParseJson(registry.saved!.secret(MountKeys.secretOAuthGrant));
    expect(savedGrant?.accessToken, 'fn-access');
    expect(savedGrant?.refreshToken, 'fn-refresh');
    expect(savedGrant?.fnClientId, 'fn-client');
  });

  testWidgets('Quark FN rejects duplicate quark-fn ID immediately while allowing coexistence with Quark PC', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    var returnedSubject = 'fn-dup-sub';
    debugOplistWebViewAuthRunner = (context, {required provider, expectedAccountId, forceFreshSession = false}) async {
      return OAuthDriveGrant(
        provider: 'quark-fn',
        subject: returnedSubject,
        label: '老傅',
        accessToken: 'fn-access',
        refreshToken: 'fn-refresh',
        expiresAt: nowUnix,
        fnClientId: 'fn-client',
        fnSignKey: 'fn-sign-key',
      );
    };

    final registry = _Registry()
      ..existing.addAll([
        const StorageMount(
          id: 'quark_pc_1528478023',
          kind: StorageKind.quark,
          displayName: '我的夸克 PC',
          config: {MountKeys.quarkMode: 'pc', 'linkedQuarkUid': '1528478023'},
        ),
        const StorageMount(
          id: 'quark_fn_fn-dup-sub',
          kind: StorageKind.oauthDrive,
          displayName: '老傅夸克 FN',
          config: {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: 'fn-dup-sub'},
        ),
      ]);
    final manager = MountManager(registry);
    addTearDown(manager.dispose);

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
    await tester.ensureVisible(find.text(t.storage.kind.quark));
    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();

    // 1. Same quark-fn subject collides immediately by unique ID.
    await tester.ensureVisible(find.text('授权登录'));
    await tester.tap(find.text('授权登录'));
    await tester.pumpAndSettle();

    expect(find.text(t.storage.duplicateMount(name: '老傅夸克 FN')), findsOneWidget);
    expect(find.text('尚未验证夸克 · 飞牛 FN账号'), findsOneWidget);
    expect(registry.saved, isNull);

    // 2. A distinct quark-fn subject coexists cleanly alongside the Quark PC mount.
    returnedSubject = 'fn-fresh-sub';
    await tester.ensureVisible(find.text('授权登录'));
    await tester.tap(find.text('授权登录'));
    await tester.pumpAndSettle();

    expect(find.text('老傅'), findsOneWidget);
  });

  testWidgets('Mobile Quark uses FN OAuth only and hides PC QR mode', (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
          home: const MountEditScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(t.storage.kind.quark));
    await tester.tap(find.text(t.storage.kind.quark));
    await tester.pumpAndSettle();

    expect(find.byType(OAuthDriveForm), findsOneWidget);
    expect(find.text(t.storage.quarkModePc), findsNothing);
    expect(find.text('飞牛 FN 授权'), findsNothing);
  });

  testWidgets('TV mode makes MountsScreen, MountEditScreen, and DriveMountSettingsPage strictly read-only', (
    tester,
  ) async {
    TvDetectionService.debugSetAppleTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetAppleTVOverride(null));

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    await registry.upsert(
      StorageMount(
        id: 'quark_fn_tv-1',
        kind: StorageKind.oauthDrive,
        displayName: '我的夸克 FN',
        config: const {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: 'tv-1'},
        secrets: {
          MountKeys.secretOAuthGrant: const OAuthDriveGrant(
            provider: 'quark-fn',
            subject: 'tv-1',
            label: 'TV',
            accessToken: 'acc-tv',
            refreshToken: 'ref-tv',
          ).toJsonString(),
        },
      ),
    );
    final manager = MountManager(
      registry,
      driveHttpClientFactory: () => MockClient(
        (_) async => http.Response(
          jsonEncode({
            'data': {'user_id': 'tv-1'},
          }),
          200,
        ),
      ),
    );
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
          child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const MountsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('我的夸克 FN'), findsOneWidget);
    expect(find.text(t.storage.addMount), findsNothing);
    expect(find.byTooltip(t.storage.addMount), findsNothing);
    expect(find.byTooltip(t.common.options), findsNothing);
    expect(find.text('刷新令牌'), findsNothing);
    expect(find.text(t.storage.remove), findsNothing);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: const MountEditScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('电视端仅支持查看与播放'), findsOneWidget);
    expect(find.text(t.storage.chooseType), findsNothing);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: DriveMountSettingsPage.forProvider(OAuthDriveProvider.pan115, onSaved: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('电视端仅支持查看与播放'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Mobile keeps Quark PC mounts read-only while allowing Quark FN and other mounts to manage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    const pcMount = StorageMount(
      id: 'quark_pc_12345',
      kind: StorageKind.quark,
      displayName: '我的夸克 PC',
      config: {MountKeys.quarkMode: 'pc', 'linkedQuarkUid': '12345'},
    );
    await registry.upsert(pcMount);
    await registry.upsert(
      StorageMount(
        id: 'quark_fn_67890',
        kind: StorageKind.oauthDrive,
        displayName: '我的夸克 FN',
        config: const {MountKeys.driveProvider: 'quark-fn', MountKeys.driveAccount: '67890'},
        secrets: {
          MountKeys.secretOAuthGrant: const OAuthDriveGrant(
            provider: 'quark-fn',
            subject: '67890',
            label: 'FN',
            accessToken: 'acc-fn',
            refreshToken: 'ref-fn',
          ).toJsonString(),
        },
      ),
    );
    final manager = MountManager(
      registry,
      driveHttpClientFactory: () => MockClient(
        (_) async => http.Response(
          jsonEncode({
            'data': {'user_id': '67890'},
          }),
          200,
        ),
      ),
    );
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
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
            home: const MountsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pcCard = find.ancestor(of: find.text('我的夸克 PC'), matching: find.byType(Card));
    final fnCard = find.ancestor(of: find.text('我的夸克 FN'), matching: find.byType(Card));
    expect(find.descendant(of: pcCard, matching: find.text('夸克 PC 挂载仅支持在电脑端管理')), findsOneWidget);
    expect(find.descendant(of: pcCard, matching: find.byTooltip(t.common.options)), findsNothing);
    expect(find.descendant(of: fnCard, matching: find.byTooltip(t.common.options)), findsOneWidget);
    expect(find.byTooltip(t.storage.addMount), findsOneWidget);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
          home: const MountEditScreen(mount: pcMount),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('仅支持在电脑端管理'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Aliyun on Windows uses OpenList WebView auth without DSplay login, picks folder, saves, and rejects duplicates',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1050);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const returnedSubject = 'ali-sub-1';
      var runnerCalls = 0;
      final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 7200;

      debugOplistWebViewAuthRunner =
          (context, {required provider, expectedAccountId, forceFreshSession = false}) async {
            runnerCalls++;
            expect(provider, OAuthDriveProvider.aliyun);
            return OAuthDriveGrant(
              provider: 'aliyun',
              subject: returnedSubject,
              label: 'Aliyun Tester',
              accessToken: 'ali-acc',
              refreshToken: 'ali-ref',
              expiresAt: nowUnix,
              space: 'ali-drive-1',
              tokenSource: OAuthDriveGrant.tokenSourceOplist,
              oplistDriver: 'alicloud_go',
              oplistOrigin: 'https://api.oplist.org',
            );
          };

      final driveHttp = MockClient((req) async {
        if (req.url.host == 'openapi.alipan.com' && req.url.path == '/adrive/v1.0/openFile/list') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          final parentId = body['parent_file_id'];
          return http.Response(
            jsonEncode({
              'items': [
                if (parentId == 'root') {'file_id': 'ali-folder-1', 'name': 'Movies', 'type': 'folder'},
              ],
            }),
            200,
          );
        }
        throw StateError('Unexpected Aliyun HTTP call: ${req.url}');
      });

      final registry = _Registry();
      final manager = MountManager(registry, driveHttpClientFactory: () => driveHttp);
      addTearDown(manager.dispose);

      await tester.pumpWidget(
        Provider<MountManager>.value(
          value: manager,
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MountEditScreen())),
                    child: const Text('Open mounts'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open mounts'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(OAuthDriveProvider.aliyun.label));
      await tester.tap(find.text(OAuthDriveProvider.aliyun.label));
      await tester.pumpAndSettle();

      // No DSplay sign-in gate is shown for OpenList WebView on Windows.
      expect(find.text('需要先登录 DSplay 账号'), findsNothing);
      expect(find.text('授权登录'), findsOneWidget);

      await tester.tap(find.text('授权登录'));
      await tester.pumpAndSettle();
      expect(runnerCalls, 1);
      expect(find.text('Aliyun Tester'), findsOneWidget);

      await tester.ensureVisible(find.text(t.storage.addScanFolder));
      await tester.tap(find.text(t.storage.addScanFolder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Movies'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      expect(find.text('/Movies'), findsOneWidget);

      await tester.ensureVisible(find.text('测试连接并保存挂载'));
      await tester.tap(find.text('测试连接并保存挂载'));
      await tester.pumpAndSettle();

      expect(registry.saved, isNotNull);
      expect(registry.saved!.id, 'drive_aliyun_ali-sub-1');
      expect(registry.saved!.configStringList(MountKeys.includePaths), ['/Movies']);
      final savedGrant = OAuthDriveGrant.tryParseJson(registry.saved!.secret(MountKeys.secretOAuthGrant));
      expect(savedGrant?.tokenSource, OAuthDriveGrant.tokenSourceOplist);
      expect(savedGrant?.space, 'ali-drive-1');

      // Duplicate account check rejects re-adding the same Aliyun account.
      registry.existing.add(registry.saved!);
      registry.saved = null;
      await tester.tap(find.text('Open mounts'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(OAuthDriveProvider.aliyun.label));
      await tester.tap(find.text(OAuthDriveProvider.aliyun.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('授权登录'));
      await tester.pumpAndSettle();
      expect(find.text(t.storage.duplicateMount(name: OAuthDriveProvider.aliyun.label)), findsOneWidget);
      expect(registry.saved, isNull);
    },
  );

  testWidgets('Aliyun on Linux stays off OpenList WebView path and requires DSplay login', (tester) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    expect(supportsOplistWebViewAuth(TargetPlatform.linux), isFalse);
    expect(supportsOplistWebViewAuth(TargetPlatform.windows), isTrue);
    expect(supportsOplistWebViewAuth(TargetPlatform.macOS), isTrue);
    expect(supportsOplistWebViewAuth(TargetPlatform.android), isTrue);
    expect(supportsOplistWebViewAuth(TargetPlatform.iOS), isTrue);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.linux),
          home: DriveMountSettingsPage.forProvider(OAuthDriveProvider.aliyun, onSaved: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('需要先登录 DSplay 账号'), findsOneWidget);
    expect(find.text('授权登录'), findsNothing);
  });

  testWidgets('115, 123, OneDrive, Baidu, and Quark FN use WebView auth on Windows without DSplay login', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final providers = [
      OAuthDriveProvider.pan115,
      OAuthDriveProvider.pan123,
      OAuthDriveProvider.oneDrivePersonal,
      OAuthDriveProvider.baidu,
      OAuthDriveProvider.quarkFn,
    ];
    final calledProviders = <OAuthDriveProvider>[];
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;

    debugOplistWebViewAuthRunner = (context, {required provider, expectedAccountId, forceFreshSession = false}) async {
      calledProviders.add(provider);
      return OAuthDriveGrant(
        provider: provider.id,
        subject: 'sub-${provider.id}',
        label: 'Account ${provider.id}',
        accessToken: 'acc-${provider.id}',
        refreshToken: 'ref-${provider.id}',
        expiresAt: nowUnix,
        fnClientId: provider == OAuthDriveProvider.quarkFn ? 'fn-c' : '',
        fnSignKey: provider == OAuthDriveProvider.quarkFn ? 'fn-k' : '',
        tokenSource: provider == OAuthDriveProvider.quarkFn ? '' : OAuthDriveGrant.tokenSourceOplist,
      );
    };

    for (final provider in providers) {
      await tester.pumpWidget(
        InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: DriveMountSettingsPage.forProvider(provider, onSaved: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要先登录 DSplay 账号'), findsNothing, reason: provider.id);
      expect(find.text('授权登录'), findsOneWidget, reason: provider.id);
      await tester.tap(find.text('授权登录'));
      await tester.pumpAndSettle();
      expect(find.text('Account ${provider.id}'), findsOneWidget, reason: provider.id);
    }

    expect(calledProviders, providers);
  });

  testWidgets('Linux keeps DSplay server browser OAuth flow when signed into DSplay', (tester) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final launchedUrls = <Uri>[];
    debugOAuthDriveUrlLauncher = (url) async {
      launchedUrls.add(url);
      return true;
    };
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final api = CloudApiClient(
      baseUrl: 'https://dsplay.example',
      accessToken: 'viewer',
      httpClient: MockClient((req) async {
        return switch (req.url.path) {
          '/api/v1/drive/oauth/115/start' => http.Response(
            jsonEncode({'id': 'login-115', 'url': 'https://dsplay.example/begin-115', 'expires_in': 600}),
            200,
          ),
          '/api/v1/drive/logins/login-115' => http.Response(
            jsonEncode({
              'status': 'complete',
              'account': 'u115',
              'grant': {
                'provider': '115',
                'subject': 'u115',
                'label': 'Linux 115',
                'access_token': 'acc-115',
                'refresh_token': 'ref-115',
                'expires_at': nowUnix,
              },
            }),
            200,
          ),
          _ => throw StateError('Unexpected: ${req.url}'),
        };
      }),
    );

    final registry = _Registry();
    final manager = MountManager(registry, driveSession: () => api);
    final binder = _Binder(api);
    addTearDown(manager.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DSplaySessionBinder>.value(value: binder),
          Provider<MountManager>.value(value: manager),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.linux),
            home: DriveMountSettingsPage.forProvider(OAuthDriveProvider.pan115, onSaved: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('浏览器验证登录'), findsOneWidget);
    await tester.tap(find.text('浏览器验证登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('授权登录115 网盘'), findsOneWidget);
    expect(launchedUrls, [Uri.parse('https://dsplay.example/begin-115')]);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Linux 115'), findsOneWidget);
  });

  testWidgets('天翼云盘 on Desktop authorizes via QR without DSplay login and saves drive_189 mount', (tester) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    debugPan189QrLoginOverride = (context, {expectedAccountId}) async {
      return const OAuthDriveGrant(
        provider: '189',
        subject: '13800001890',
        label: '13800001890',
        accessToken: 'at-189',
        refreshToken: 'rt-189',
        sessionKey: 'sk-189',
        sessionSecret: 'ss-189',
        tokenSource: OAuthDriveGrant.tokenSourceDirect,
      );
    };

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final registry = MountRegistry(db);
    final driveHttp = MockClient((req) async {
      if (req.url.host == 'api.cloud.189.cn' && req.url.path == '/listFiles.action') {
        return http.Response(
          jsonEncode({
            'fileListAO': {'count': 0, 'folderList': [], 'fileList': []},
          }),
          200,
        );
      }
      throw StateError('Unexpected HTTP call: ${req.url}');
    });
    final manager = MountManager(registry, driveHttpClientFactory: () => driveHttp);
    final repo = LibraryRepository(db);
    final scans = LibraryScanService(repository: repo, scanner: LibraryScanner(db, repo), mounts: manager);
    addTearDown(() async {
      scans.dispose();
      await manager.dispose();
      await db.close();
    });

    var saved = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MountManager>.value(value: manager),
          ChangeNotifierProvider<LibraryScanService>.value(value: scans),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: DriveMountSettingsPage.forProvider(OAuthDriveProvider.pan189, onSaved: () => saved = true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('需要先登录 DSplay 账号'), findsNothing);
    expect(find.text('扫码登录'), findsOneWidget);
    await tester.tap(find.text('扫码登录'));
    await tester.pumpAndSettle();
    expect(find.text('13800001890'), findsOneWidget);

    await tester.tap(find.text('测试连接并保存挂载'));
    await tester.pumpAndSettle();
    expect(saved, isTrue);

    final persisted = await registry.get('drive_189_13800001890');
    expect(persisted, isNotNull);
    expect(persisted!.displayName, '天翼云盘');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('天翼云盘 settings page shows desktop-only notice on Android phone', (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.android),
          home: DriveMountSettingsPage.forProvider(OAuthDriveProvider.pan189, onSaved: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('仅支持在电脑端添加与管理'), findsOneWidget);
    expect(find.text('扫码登录'), findsNothing);
  });

  testWidgets('光鸭云盘 and 中国移动云盘 use WebView auth without DSplay login', (tester) async {
    tester.view.physicalSize = const Size(1200, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final called = <OAuthDriveProvider>[];
    debugOplistWebViewAuthRunner = (context, {required provider, expectedAccountId, forceFreshSession = false}) async {
      called.add(provider);
      return OAuthDriveGrant(
        provider: provider.id,
        subject: 'sub-${provider.id}',
        label: 'User ${provider.id}',
        accessToken: 'acc-${provider.id}',
        refreshToken: 'ref-${provider.id}',
        tokenSource: OAuthDriveGrant.tokenSourceDirect,
      );
    };

    for (final provider in [OAuthDriveProvider.guangyapan, OAuthDriveProvider.pan139]) {
      await tester.pumpWidget(
        InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark).copyWith(platform: TargetPlatform.windows),
            home: DriveMountSettingsPage.forProvider(provider, onSaved: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要先登录 DSplay 账号'), findsNothing);
      expect(find.text('授权登录'), findsOneWidget);
      await tester.tap(find.text('授权登录'));
      await tester.pumpAndSettle();
      expect(find.text('User ${provider.id}'), findsOneWidget);
    }

    expect(called, [OAuthDriveProvider.guangyapan, OAuthDriveProvider.pan139]);
  });
}
