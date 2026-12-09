import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/connection/connection.dart';
import 'package:dsplay/connection/connection_registry.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/library/member_source_store.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/session/app_session_controller.dart';
import 'package:dsplay/session/app_session_models.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:dsplay/profiles/active_profile_provider.dart';
import 'package:dsplay/profiles/plex_home_service.dart';
import 'package:dsplay/profiles/profile.dart';
import 'package:dsplay/profiles/profile_connection.dart';
import 'package:dsplay/profiles/profile_connection_registry.dart';
import 'package:dsplay/profiles/profile_registry.dart';
import 'package:dsplay/screens/profile/profile_detail_screen.dart';
import 'package:dsplay/services/storage_service.dart';
import 'package:dsplay/utils/platform_detector.dart';
import 'package:dsplay/widgets/backend_badge.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/backend_client_fixtures.dart';
import '../../test_helpers/prefs.dart';
import '../../test_helpers/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    TvDetectionService.debugSetAppleTVOverride(null);
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  testWidgets('a restored server awaiting authorization counts as a configured connection', (tester) async {
    CredentialVault.resetKeyForTesting();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final mounts = MountManager(MountRegistry(db));
    final session = AppSessionController(db: db, mountManager: mounts);
    final account = SelfHostedSession(
      serverUrl: 'https://example.test',
      username: 'alice',
      nickname: 'Alice',
      accessToken: 'token',
      accountId: '1',
    );
    session.debugSetStateForTesting(mode: AppLoginMode.selfHosted, selfHostedSession: account);
    final server = testJellyfinConnection(serverName: 'Synced server');
    final store = MemberSourceStore(db);
    try {
      await db.customStatement('INSERT INTO member_sync_active VALUES (1,?)', [account.scopeKey]);
      await store.putConnection(server);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDatabase>.value(value: db),
            ChangeNotifierProvider<AppSessionController>.value(value: session),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              theme: ThemeData(extensions: const [testMonoTokens]),
              home: const ServerConnectionsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('添加外部服务器'), findsOneWidget);
      expect(find.text('Synced server'), findsOneWidget);
      expect(find.byType(BackendIconBadge), findsOneWidget);
      expect(find.text(t.profiles.noConnections), findsNothing);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byTooltip(t.connections.addConnection)),
        findsOneWidget,
      );
      await store.put('connection', server.id, null, expectedScope: account.scopeKey);
      await tester.pumpAndSettle();
      expect(find.text(t.profiles.noConnections), findsOneWidget);
      expect(find.text(t.connections.addConnection), findsOneWidget);
      expect(find.byTooltip(t.connections.addConnection), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      session.dispose();
      await mounts.dispose();
      await db.close();
    }
  });

  for (final (mediaSourcesOnly, hasServer) in [(false, false), (true, false), (true, true)]) {
    testWidgets('remote back pops the manage profile page (mediaSourcesOnly=$mediaSourcesOnly, hasServer=$hasServer)', (
      tester,
    ) async {
      TvDetectionService.debugSetAppleTVOverride(true);
      // Simulated TV device, not desktop force-TV: keep locked keyboard mode.
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final profile = Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1));
      final profiles = _FakeProfileRegistry(db, [profile]);
      final server = testJellyfinConnection(serverName: 'Local fixture');
      final connections = _FakeConnectionRegistry(db, [if (hasServer) server]);
      final profileConnections = _FakeProfileConnectionRegistry(db, [
        if (hasServer) ProfileConnection(profileId: profile.id, connectionId: server.id, userIdentifier: server.userId),
      ]);
      final storage = await StorageService.getInstance();
      final plexHome = PlexHomeService(
        connections: connections,
        profileConnections: profileConnections,
        storage: storage,
        plexHomeUserFetcher: (_) async => const [],
      );
      // The screen reads its avatar through this provider, exactly as it does
      // under the app-lifetime scope in main.dart. Left uninitialized: this test
      // is about TV back handling, and an idle provider yields no avatar without
      // opening stream subscriptions the test would have to settle.
      final activeProfile = ActiveProfileProvider(
        registry: profiles,
        plexHome: plexHome,
        connections: connections,
        profileConnections: profileConnections,
        storage: storage,
      );
      addTearDown(() async {
        activeProfile.dispose();
        await plexHome.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              Provider<ProfileRegistry>.value(value: profiles),
              Provider<ProfileConnectionRegistry>.value(value: profileConnections),
              Provider<ConnectionRegistry>.value(value: connections),
              Provider<PlexHomeService>.value(value: plexHome),
              ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
            ],
            child: InputModeTracker(
              child: MaterialApp(
                theme: ThemeData(extensions: const [testMonoTokens]),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ProfileDetailScreen(profile: profile, mediaSourcesOnly: mediaSourcesOnly),
                            ),
                          );
                        },
                        child: const Text('Open profile'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open profile'));
      await tester.pumpAndSettle();
      if (mediaSourcesOnly) {
        final action = find.descendant(of: find.byType(AppBar), matching: find.byTooltip(t.connections.addConnection));
        expect(find.text(t.profiles.noConnections), hasServer ? findsNothing : findsOneWidget);
        expect(find.text(t.connections.addConnection), hasServer ? findsNothing : findsOneWidget);
        expect(action, hasServer ? findsOneWidget : findsNothing);
        if (hasServer) {
          expect(find.text(server.displayLabel), findsOneWidget);
          expect(find.byType(BackendIconBadge), findsOneWidget);
        }
        expect(find.byType(TextField), findsNothing);
        expect(find.text(t.profiles.deleteProfileButton), findsNothing);
        await tester.tap(hasServer ? action : find.text(t.connections.addConnection));
        await tester.pumpAndSettle();
        expect(find.text('Connect to Emby'), findsOneWidget);
        expect(find.text('Connect to Jellyfin'), findsOneWidget);
        expect(find.text('Sign in with Plex'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
        await tester.pumpAndSettle();
        expect(find.text('Open profile'), findsOneWidget);
        return;
      }
      final fieldFinder = find.byType(TextField);
      expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsNothing);
      expect(tester.widget<TextField>(fieldFinder).readOnly, isFalse);
      await tester.showKeyboard(fieldFinder);

      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
      await tester.pumpAndSettle();

      expect(find.text(t.profiles.connectionsLabel), findsOneWidget);
      expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsNothing);
      expect(tester.widget<TextField>(fieldFinder).readOnly, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
      await tester.pumpAndSettle();

      expect(find.text('Open profile'), findsOneWidget);
      expect(find.text(t.profiles.connectionsLabel), findsNothing);
    });
  }
}

class _FakeConnectionRegistry extends ConnectionRegistry {
  _FakeConnectionRegistry(super.db, this.entries);
  final List<Connection> entries;

  @override
  Future<List<Connection>> list() async => entries;

  // Synthetic stream: a real drift watch leaves the stream store's
  // keep-alive timer pending when the test ends.
  @override
  Stream<List<Connection>> watchConnections() => Stream.value(entries);
}

class _FakeProfileRegistry extends ProfileRegistry {
  _FakeProfileRegistry(super.db, this._profiles);

  final List<Profile> _profiles;

  @override
  Stream<List<Profile>> watchProfiles() => Stream.value(_profiles);
}

class _FakeProfileConnectionRegistry extends ProfileConnectionRegistry {
  _FakeProfileConnectionRegistry(super.db, this.entries);
  final List<ProfileConnection> entries;

  @override
  Stream<List<ProfileConnection>> watchForProfile(String profileId) => Stream.value(entries);
}
