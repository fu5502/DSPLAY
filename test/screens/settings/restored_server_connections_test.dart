import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/connection/connection.dart';
import 'package:dsplay/connection/connection_registry.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/input_mode_tracker.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/library/member_source_store.dart';
import 'package:dsplay/profiles/active_profile_provider.dart';
import 'package:dsplay/profiles/plex_home_service.dart';
import 'package:dsplay/profiles/profile.dart';
import 'package:dsplay/profiles/profile_connection_registry.dart';
import 'package:dsplay/profiles/profile_registry.dart';
import 'package:dsplay/screens/settings/restored_server_connections.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/services/storage_service.dart';
import 'package:dsplay/session/app_session_controller.dart';
import 'package:dsplay/session/app_session_models.dart';
import 'package:dsplay/storage/mount_manager.dart';
import 'package:dsplay/storage/mount_registry.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/backend_client_fixtures.dart';
import '../../test_helpers/prefs.dart';
import '../../test_helpers/theme.dart';

/// The synced authorization exists so a device restored from account sync does
/// not have to type the server password again. The two things that must not
/// regress: the card says so, and one tap produces the same connection and
/// profile binding a fresh sign-in would.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  testWidgets('a synced authorization is enabled without a password', (tester) async {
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
    final server = testJellyfinConnection(serverName: 'Synced server', accessToken: 'synced-token');
    final store = MemberSourceStore(db);
    final profile = Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1));
    final profiles = ProfileRegistry(db);
    final connections = ConnectionRegistry(db);
    final profileConnections = ProfileConnectionRegistry(db);
    final storage = await StorageService.getInstance();
    final plexHome = _NoTimerPlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      storage: storage,
    );
    final activeProfiles = _NoWatchActiveProfileProvider(
      registry: profiles,
      plexHome: plexHome,
      connections: connections,
      profileConnections: profileConnections,
      storage: storage,
    );
    try {
      await db.customStatement('INSERT INTO member_sync_active VALUES (1,?)', [account.scopeKey]);
      await profiles.upsert(profile);
      await store.putConnection(server);
      await store.putAuthorization(server);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDatabase>.value(value: db),
            Provider<StorageService>.value(value: storage),
            Provider<ProfileRegistry>.value(value: profiles),
            Provider<ConnectionRegistry>.value(value: connections),
            Provider<ProfileConnectionRegistry>.value(value: profileConnections),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfiles),
            ChangeNotifierProvider<AppSessionController>.value(value: session),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              theme: ThemeData(extensions: const [testMonoTokens]),
              home: Scaffold(body: RestoredServerConnections(profile: profile)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The bookmark and its authorization share an id; the card must offer
      // the one-tap path instead of the password form.
      expect(find.text('Synced server'), findsOneWidget);
      expect(find.text('已同步授权'), findsOneWidget);
      expect(find.textContaining('点按启用'), findsOneWidget);
      expect(find.text('待授权'), findsNothing);

      await tester.tap(find.text('已同步授权'));
      await tester.pumpAndSettle();

      final restored = (await connections.list()).single as JellyfinConnection;
      expect(restored.id, server.id);
      expect(restored.accessToken, 'synced-token');
      expect(restored.baseUrls, server.baseUrls);
      final binding = (await profileConnections.listForProfile(profile.id)).single;
      expect(binding.connectionId, server.id);
      expect(binding.userToken, 'synced-token');
      expect(binding.userIdentifier, server.userId);
      // Bound and authorized locally: the card is gone.
      expect(find.text('已同步授权'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      activeProfiles.dispose();
      await plexHome.dispose();
      session.dispose();
      await mounts.dispose();
      await db.close();
    }
  });
}

class _NoTimerPlexHomeService extends PlexHomeService {
  _NoTimerPlexHomeService({required super.connections, required super.profileConnections, required super.storage});

  @override
  Future<void> start() async {}

  @override
  Future<void> reloadFromStorage() async {}
}

class _NoWatchActiveProfileProvider extends ActiveProfileProvider {
  _NoWatchActiveProfileProvider({
    required super.registry,
    required super.plexHome,
    required super.connections,
    required super.profileConnections,
    required super.storage,
  });

  @override
  Future<void> initialize() async {}
}
