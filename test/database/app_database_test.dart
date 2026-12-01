import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/database/download_operations.dart';
import 'package:ttplay/database/tvos_database_recovery_store.dart';
import 'package:ttplay/media/ids.dart';
import 'package:ttplay/models/download_models.dart';
import 'package:ttplay/services/base_shared_preferences_service.dart';
import 'package:ttplay/services/credential_vault.dart';
import 'package:ttplay/utils/active_client_scope.dart';

import '../test_helpers/download_fixtures.dart';
import '../test_helpers/prefs.dart';

void main() {
  final suite = _AppDatabaseTestSuite();
  suite.registerTests();
}

class _AppDatabaseTestSuite {
  late AppDatabase db;

  void registerTests() {
    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    _registerSchemaTests();
    _registerApiCacheTests();
    _registerDownloadedMediaTests();
    _registerOfflineWatchProgressTests();
    _registerSyncRulesTests();
  }

  void _registerSchemaTests() {
    group('schema', () {
      test('all tables are accessible and start empty', () async {
        expect(await db.select(db.downloadedMedia).get(), isEmpty);
        expect(await db.select(db.downloadOwners).get(), isEmpty);
        expect(await db.select(db.downloadQueue).get(), isEmpty);
        expect(await db.select(db.apiCache).get(), isEmpty);
        expect(await db.userDb.select(db.userDb.offlineWatchProgress).get(), isEmpty);
        expect(await db.select(db.syncRules).get(), isEmpty);
        expect(await db.userDb.select(db.userDb.connections).get(), isEmpty);
        expect(await db.userDb.select(db.userDb.profiles).get(), isEmpty);
        expect(await db.userDb.select(db.userDb.profileConnections).get(), isEmpty);
      });

      test('ProfileConnections has no profile_id FK (virtual plex_home profiles)', () async {
        // v20 dropped the profile_id FK so virtual Plex Home profiles can
        // persist join rows without a parent `profiles` row. Profile deletion
        // instead cleans up join rows explicitly (via the teardown flow's
        // ProfileConnectionCleanup.removeAllProfileConnections) before deleting
        // the profile, so the cascade isn't needed.
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.connections)
            .insert(
              ConnectionsCompanion.insert(id: 'c1', kind: 'plex', displayName: 'C1', configJson: '{}', createdAt: now),
            );
        // No `profiles` row inserted — this would have failed pre-v20.
        await db.userDb
            .into(db.userDb.profileConnections)
            .insert(
              ProfileConnectionsCompanion.insert(
                profileId: 'plex-home-c1-uuid',
                connectionId: 'c1',
                userIdentifier: 'uuid',
              ),
            );
        expect(await db.userDb.select(db.userDb.profileConnections).get(), hasLength(1));
      });

      test('ProfileConnections FK cascades when a Connection is deleted', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.connections)
            .insert(
              ConnectionsCompanion.insert(id: 'c2', kind: 'plex', displayName: 'C2', configJson: '{}', createdAt: now),
            );
        await db.userDb
            .into(db.userDb.profiles)
            .insert(
              ProfilesCompanion.insert(id: 'p2', kind: 'local', displayName: 'P2', configJson: '{}', createdAt: now),
            );
        await db.userDb
            .into(db.userDb.profileConnections)
            .insert(ProfileConnectionsCompanion.insert(profileId: 'p2', connectionId: 'c2', userIdentifier: 'u2'));

        await (db.userDb.delete(db.userDb.connections)..where((t) => t.id.equals('c2'))).go();
        expect(await db.userDb.select(db.userDb.profileConnections).get(), isEmpty);
      });

      test('hot-query indices exist in sqlite_master', () async {
        // sqlite_master rows let us assert the indices physically exist
        // without depending on Drift's `Migrator` having run them.
        final rows = await db.userDb.customSelect("SELECT name FROM sqlite_master WHERE type = 'index'").get();
        final names = rows.map((r) => r.read<String>('name')).toSet();
        expect(
          names,
          containsAll(['idx_profiles_kind', 'idx_profile_connections_profile_id', 'idx_offline_watch_progress_server']),
        );
      });

      test('desktop open removes orphaned sidecars when the main database is absent', () async {
        await db.close();
        resetSharedPreferencesForTest();
        final tempDir = await Directory.systemTemp.createTemp('plezy_db_orphaned_sidecars_test_');
        final file = File('${tempDir.path}/ttplay_downloads.db');
        final wal = File('${file.path}-wal');
        final shm = File('${file.path}-shm');
        AppDatabase? opened;

        try {
          await wal.writeAsBytes([1, 2, 3]);
          await shm.writeAsBytes([4, 5, 6]);
          final prefs = await BaseSharedPreferencesService.sharedCache();

          final bootstrap = await AppDatabase.open(
            isTvos: false,
            databaseFile: file,
            preferences: prefs,
            executorFactory: (_) => NativeDatabase.memory(),
          );
          opened = bootstrap.database;

          expect(await wal.exists(), isFalse);
          expect(await shm.exists(), isFalse);
        } finally {
          await opened?.close();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
          db = AppDatabase.forTesting(NativeDatabase.memory());
        }
      });

      test('desktop open preserves sidecars when the main database exists', () async {
        await db.close();
        resetSharedPreferencesForTest();
        final tempDir = await Directory.systemTemp.createTemp('plezy_db_live_sidecars_test_');
        final file = File('${tempDir.path}/ttplay_downloads.db');
        final wal = File('${file.path}-wal');
        final shm = File('${file.path}-shm');
        AppDatabase? opened;

        try {
          await file.writeAsBytes([0x50, 0x4c, 0x45, 0x5a, 0x59]);
          await wal.writeAsBytes([1, 2, 3]);
          await shm.writeAsBytes([4, 5, 6]);
          final prefs = await BaseSharedPreferencesService.sharedCache();

          final bootstrap = await AppDatabase.open(
            isTvos: false,
            databaseFile: file,
            preferences: prefs,
            executorFactory: (_) => NativeDatabase.memory(),
          );
          opened = bootstrap.database;

          expect(await wal.readAsBytes(), [1, 2, 3]);
          expect(await shm.readAsBytes(), [4, 5, 6]);
        } finally {
          await opened?.close();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
          db = AppDatabase.forTesting(NativeDatabase.memory());
        }
      });

      test('a different database version is rejected without rewriting its contents', () async {
        final dir = await Directory.systemTemp.createTemp('ttplay_db_version_');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/ttplay_downloads.db');
        final original = AppDatabase.forTesting(NativeDatabase(file));
        await original.customStatement('CREATE TABLE sentinel(value TEXT)');
        await original.customStatement("INSERT INTO sentinel VALUES ('keep')");
        await original.customStatement('PRAGMA user_version=46');
        await original.close();
        final before = await file.readAsBytes();

        final candidate = AppDatabase.forTesting(NativeDatabase(file));
        try {
          await expectLater(candidate.customSelect('SELECT 1').get(), throwsA(isA<StateError>()));
        } finally {
          await candidate.close();
        }
        expect(await file.readAsBytes(), before);
      });

      test('tvOS protects legacy connection and profile tokens before the first recovery snapshot', () async {
        await db.close();
        resetSharedPreferencesForTest();
        CredentialVault.resetKeyForTesting();
        final tempDir = await Directory.systemTemp.createTemp('plezy_db_credential_recovery_test_');
        final file = File('${tempDir.path}/ttplay_downloads.db');
        final prefs = await BaseSharedPreferencesService.sharedCache();
        AppDatabase? seeded;
        AppDatabase? opened;
        const accountToken = 'legacy-account-token-canary';
        const serverToken = 'legacy-server-token-canary';
        const profileToken = 'legacy-profile-token-canary';

        Future<void> expectProtectedConfig(String configJson) async {
          final config = jsonDecode(configJson) as Map<String, dynamic>;
          final protectedAccountToken = config['accountToken'] as String;
          final protectedServerToken =
              ((config['servers'] as List).single as Map<String, dynamic>)['accessToken'] as String;
          expect(CredentialVault.isProtected(protectedAccountToken), isTrue);
          expect(CredentialVault.isProtected(protectedServerToken), isTrue);
          expect(await CredentialVault.reveal(protectedAccountToken), accountToken);
          expect(await CredentialVault.reveal(protectedServerToken), serverToken);
        }

        try {
          seeded = AppDatabase.forTestingFile(file);
          await seeded.userDb.select(seeded.userDb.connections).get();
          await seeded.userDb
              .into(seeded.userDb.connections)
              .insert(
                ConnectionsCompanion.insert(
                  id: 'plex-account',
                  kind: 'plex',
                  displayName: 'Legacy Plex',
                  configJson: jsonEncode({
                    'accountToken': accountToken,
                    'servers': [
                      {'machineIdentifier': 'plex-server', 'accessToken': serverToken},
                    ],
                  }),
                  createdAt: 1000,
                ),
              );
          await seeded.userDb
              .into(seeded.userDb.profiles)
              .insert(
                ProfilesCompanion.insert(
                  id: 'profile-a',
                  kind: 'local',
                  displayName: 'Profile A',
                  configJson: '{}',
                  createdAt: 1000,
                ),
              );
          await seeded.userDb
              .into(seeded.userDb.profileConnections)
              .insert(
                ProfileConnectionsCompanion.insert(
                  profileId: 'profile-a',
                  connectionId: 'plex-account',
                  userToken: const Value(profileToken),
                  userIdentifier: 'plex-user',
                ),
              );
          await seeded.close();
          seeded = null;

          final bootstrap = await AppDatabase.open(isTvos: true, databaseFile: file, preferences: prefs);
          opened = bootstrap.database;
          expect(bootstrap.recoveryOutcome, TvosDatabaseRecoveryOutcome.adoptedExistingDatabase);

          final connectionRow = await opened.userDb.select(opened.userDb.connections).getSingle();
          final profileConnectionRow = await opened.userDb.select(opened.userDb.profileConnections).getSingle();
          await expectProtectedConfig(connectionRow.configJson);
          expect(CredentialVault.isProtected(profileConnectionRow.userToken), isTrue);
          expect(await CredentialVault.reveal(profileConnectionRow.userToken), profileToken);

          final identityRaw = prefs.getString(TvosDatabaseRecoveryStore.identityKey);
          expect(identityRaw, isNotNull);
          expect(identityRaw, isNot(contains(accountToken)));
          expect(identityRaw, isNot(contains(serverToken)));
          expect(identityRaw, isNot(contains(profileToken)));
          final envelope = jsonDecode(identityRaw!) as Map<String, dynamic>;
          final recoveryRows = envelope['rows'] as Map<String, dynamic>;
          final snapshotConnection = (recoveryRows['connections'] as List).single as Map<String, dynamic>;
          final snapshotJoin = (recoveryRows['profileConnections'] as List).single as Map<String, dynamic>;
          await expectProtectedConfig(snapshotConnection['configJson'] as String);
          final snapshotProfileToken = snapshotJoin['userToken'] as String;
          expect(CredentialVault.isProtected(snapshotProfileToken), isTrue);
          expect(await CredentialVault.reveal(snapshotProfileToken), profileToken);
        } finally {
          await opened?.close();
          await seeded?.close();
          CredentialVault.resetKeyForTesting();
          await tempDir.delete(recursive: true);
          db = AppDatabase.forTesting(NativeDatabase.memory());
        }
      });
    });
  }

  void _registerApiCacheTests() {
    group('ApiCache', () {
      test('default pinned=false, custom pinned=true is honored', () async {
        await db.into(db.apiCache).insert(ApiCacheCompanion.insert(cacheKey: 'k1', data: 'a'));
        await db
            .into(db.apiCache)
            .insert(ApiCacheCompanion.insert(cacheKey: 'k2', data: 'b', pinned: const Value(true)));

        final rows = await (db.select(db.apiCache)..orderBy([(t) => OrderingTerm.asc(t.cacheKey)])).get();
        expect(rows.map((r) => r.pinned).toList(), [false, true]);
      });

      test('cacheKey is the primary key (duplicate insert without replace fails)', () async {
        await db.into(db.apiCache).insert(ApiCacheCompanion.insert(cacheKey: 'dup', data: 'first'));
        expect(
          () => db.into(db.apiCache).insert(ApiCacheCompanion.insert(cacheKey: 'dup', data: 'second')),
          throwsA(isA<Exception>()),
        );
      });
    });
  }

  void _registerDownloadedMediaTests() {
    group('DownloadedMedia', () {
      Future<int> insertMovie({
        String serverId = 'srv1',
        String? clientScopeId,
        String ratingKey = '100',
        int status = 0, // queued
        int progress = 0,
      }) async {
        return db
            .into(db.downloadedMedia)
            .insert(
              DownloadedMediaCompanion.insert(
                serverId: serverId,
                clientScopeId: Value(clientScopeId),
                ratingKey: ratingKey,
                globalKey: '$serverId:$ratingKey',
                type: 'movie',
                status: status,
                progress: Value(progress),
              ),
            );
      }

      test('insert + select round-trip preserves fields', () async {
        await insertMovie();

        final rows = await db.select(db.downloadedMedia).get();
        expect(rows, hasLength(1));
        expect(rows.first.serverId, 'srv1');
        expect(rows.first.clientScopeId, isNull);
        expect(rows.first.ratingKey, '100');
        expect(rows.first.globalKey, 'srv1:100');
        expect(rows.first.type, 'movie');
        expect(rows.first.status, 0);
        expect(rows.first.progress, 0);
        expect(rows.first.downloadedBytes, 0); // default
        expect(rows.first.retryCount, 0); // default
        expect(rows.first.mediaIndex, 0); // default
        expect(rows.first.bgTaskId, isNull);
        expect(rows.first.totalBytes, isNull);
      });

      test('clientScopeId is persisted for user-scoped downloads', () async {
        await insertMovie(serverId: 'jf-machine', clientScopeId: 'jf-machine/user-a');

        final row = await db.select(db.downloadedMedia).getSingle();
        expect(row.serverId, 'jf-machine');
        expect(row.clientScopeId, 'jf-machine/user-a');
      });

      test('globalKey unique constraint blocks duplicate insert', () async {
        await insertMovie();
        expect(insertMovie(), throwsA(isA<Exception>()));
      });

      test('getAllDownloadedMetadata returns only completed items', () async {
        await insertMovie(ratingKey: '1', status: DownloadStatus.queued.index);
        await insertMovie(ratingKey: '2', status: DownloadStatus.completed.index);
        await insertMovie(ratingKey: '3', status: DownloadStatus.failed.index);
        await insertMovie(ratingKey: '4', status: DownloadStatus.completed.index);

        final completed = await db.getAllDownloadedMetadata();
        expect(completed.map((i) => i.ratingKey).toSet(), {'2', '4'});
      });

      test('download owners keep profile visibility separate for one physical row', () async {
        await insertMovie(ratingKey: '1', status: DownloadStatus.completed.index);

        await db.addDownloadOwner(profileId: 'profile-a', globalKey: 'srv1:1');
        await db.addDownloadOwner(profileId: 'profile-b', globalKey: 'srv1:1');

        expect(await db.getDownloadOwnerKeysForProfile('profile-a'), {'srv1:1'});
        expect(await db.getDownloadOwnerKeysForProfile('profile-b'), {'srv1:1'});
        expect(await db.getValidDownloadOwnersForKey('srv1:1'), hasLength(2));

        await db.removeDownloadOwner(profileId: 'profile-a', globalKey: 'srv1:1');
        expect(await db.getDownloadOwnerKeysForProfile('profile-a'), isEmpty);
        expect(await db.hasDownloadOwner('srv1:1'), isTrue);
        expect(await db.hasDownloadOwner('srv1:1', excludingProfileId: 'profile-b'), isFalse);
      });

      test('shared owner release rebinds only incomplete media and retains the final owner', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final profileId in const ['profile-a', 'profile-b']) {
          await db.userDb
              .into(db.userDb.profiles)
              .insert(
                ProfilesCompanion.insert(
                  id: profileId,
                  kind: 'local',
                  displayName: profileId,
                  configJson: '{}',
                  createdAt: now,
                ),
              );
        }

        Future<void> seedOwners(String globalKey) async {
          await db.addDownloadOwner(
            profileId: 'profile-a',
            globalKey: globalKey,
            backendId: 'plex',
            clientScopeId: 'srv1/plex-profile/profile-a',
          );
          await db.addDownloadOwner(
            profileId: 'profile-b',
            globalKey: globalKey,
            backendId: 'plex',
            clientScopeId: 'srv1/plex-profile/profile-b',
          );
        }

        await insertMovie(
          clientScopeId: 'srv1/plex-profile/profile-a',
          ratingKey: 'queued-shared',
          status: DownloadStatus.queued.index,
        );
        await seedOwners('srv1:queued-shared');

        final queuedResult = await db.removeSharedDownloadOwnerAndRebindIncompleteMedia(
          profileId: 'profile-a',
          globalKey: 'srv1:queued-shared',
        );

        expect(queuedResult.hasRemainingOwner, isTrue);
        expect(queuedResult.removedOwner?.profileId, 'profile-a');
        expect((await db.getDownloadedMedia('srv1:queued-shared'))?.clientScopeId, 'srv1/plex-profile/profile-b');
        expect(await db.getDownloadOwner(profileId: 'profile-a', globalKey: 'srv1:queued-shared'), isNull);
        expect(await db.getDownloadOwner(profileId: 'profile-b', globalKey: 'srv1:queued-shared'), isNotNull);

        final finalOwnerResult = await db.removeSharedDownloadOwnerAndRebindIncompleteMedia(
          profileId: 'profile-b',
          globalKey: 'srv1:queued-shared',
        );
        expect(finalOwnerResult.hasRemainingOwner, isFalse);
        expect(await db.getDownloadOwner(profileId: 'profile-b', globalKey: 'srv1:queued-shared'), isNotNull);

        await insertMovie(
          clientScopeId: 'srv1/plex-profile/profile-a',
          ratingKey: 'completed-shared',
          status: DownloadStatus.completed.index,
        );
        await seedOwners('srv1:completed-shared');

        final completedResult = await db.removeSharedDownloadOwnerAndRebindIncompleteMedia(
          profileId: 'profile-a',
          globalKey: 'srv1:completed-shared',
        );

        expect(completedResult.hasRemainingOwner, isTrue);
        expect((await db.getDownloadedMedia('srv1:completed-shared'))?.clientScopeId, 'srv1/plex-profile/profile-a');
      });

      test('adoptLegacyDownloadsForProfile claims only ownerless physical rows', () async {
        await insertMovie(ratingKey: '1', status: DownloadStatus.completed.index);
        await insertMovie(ratingKey: '2', status: DownloadStatus.completed.index);
        await db.addDownloadOwner(profileId: 'profile-existing', globalKey: 'srv1:2');

        await db.adoptLegacyDownloadsForProfile('profile-a');

        expect(await db.getDownloadOwnerKeysForProfile('profile-a'), {'srv1:1'});
        expect(await db.getDownloadOwnerKeysForProfile('profile-existing'), {'srv1:2'});
      });

      test(
        'ownerless Jellyfin download adopts the profile connection scope instead of the removed user scope',
        () async {
          final now = DateTime.now().millisecondsSinceEpoch;
          await db.userDb
              .into(db.userDb.profiles)
              .insert(
                ProfilesCompanion.insert(
                  id: 'profile-b',
                  kind: 'local',
                  displayName: 'Profile B',
                  configJson: '{}',
                  createdAt: now,
                ),
              );
          await db.userDb
              .into(db.userDb.connections)
              .insert(
                ConnectionsCompanion.insert(
                  id: 'jf-machine/user-b',
                  kind: 'jellyfin',
                  displayName: 'User B',
                  configJson: jsonEncode({'serverMachineId': 'jf-machine', 'userId': 'user-b'}),
                  createdAt: now,
                ),
              );
          await db.userDb
              .into(db.userDb.profileConnections)
              .insert(
                ProfileConnectionsCompanion.insert(
                  profileId: 'profile-b',
                  connectionId: 'jf-machine/user-b',
                  userIdentifier: 'user-b',
                ),
              );
          await insertMovie(
            serverId: 'jf-machine',
            clientScopeId: 'jf-machine/user-a',
            ratingKey: 'ownerless',
            status: DownloadStatus.completed.index,
          );

          await db.adoptLegacyDownloadsForProfile('profile-b');

          final row = await db.getDownloadedMedia('jf-machine:ownerless');
          final owner = await db.getDownloadOwner(profileId: 'profile-b', globalKey: 'jf-machine:ownerless');
          expect(row?.clientScopeId, 'jf-machine/user-b');
          expect(owner?.backend, 'jellyfin');
          expect(owner?.clientScopeId, 'jf-machine/user-b');
        },
      );

      test('ownerless Jellyfin download defers adoption when the profile has multiple user scopes', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final userId in const ['user-b', 'user-c']) {
          await db.userDb
              .into(db.userDb.connections)
              .insert(
                ConnectionsCompanion.insert(
                  id: 'jf-machine/$userId',
                  kind: 'jellyfin',
                  displayName: userId,
                  configJson: '{}',
                  createdAt: now,
                ),
              );
          await db.userDb
              .into(db.userDb.profileConnections)
              .insert(
                ProfileConnectionsCompanion.insert(
                  profileId: 'profile-b',
                  connectionId: 'jf-machine/$userId',
                  userIdentifier: userId,
                ),
              );
        }
        await insertMovie(
          serverId: 'jf-machine',
          clientScopeId: 'jf-machine/user-a',
          ratingKey: 'ambiguous',
          status: DownloadStatus.completed.index,
        );

        await db.adoptLegacyDownloadsForProfile('profile-b');

        expect(await db.getDownloadOwnerKeysForProfile('profile-b'), isEmpty);
        expect((await db.getDownloadedMedia('jf-machine:ambiguous'))?.clientScopeId, 'jf-machine/user-a');
      });

      test('legacy Plex download adoption respects the persisted profile scope', () async {
        final profileAScope = buildPlexProfileScopeId(serverId: ServerId('srv1'), profileId: 'profile-a');
        await insertMovie(
          clientScopeId: profileAScope,
          ratingKey: 'profile-a-item',
          status: DownloadStatus.completed.index,
        );

        await db.adoptLegacyDownloadsForProfile('profile-b');
        expect(await db.getDownloadOwnerKeysForProfile('profile-b'), isEmpty);

        await db.adoptLegacyDownloadsForProfile('profile-a');
        expect(await db.getDownloadOwnerKeysForProfile('profile-a'), {'srv1:profile-a-item'});
      });
    });
  }

  void _registerOfflineWatchProgressTests() {
    group('OfflineWatchProgress', () {
      Future<int> insertAction({
        String serverId = 's',
        required String ratingKey,
        String? profileId,
        String? clientScopeId,
        required String actionType,
        required int updatedAt,
      }) {
        return db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: serverId,
                profileId: Value(profileId),
                clientScopeId: Value(clientScopeId),
                ratingKey: ratingKey,
                globalKey: '$serverId:$ratingKey',
                actionType: actionType,
                createdAt: updatedAt,
                updatedAt: updatedAt,
              ),
            );
      }

      test('upsertProgressAction inserts a new progress row', () async {
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          ratingKey: '42',
          viewOffset: 5000,
          duration: 10000,
          shouldMarkWatched: false,
        );

        final rows = await db.userDb.select(db.userDb.offlineWatchProgress).get();
        expect(rows, hasLength(1));
        expect(rows.first.globalKey, 'srv:42');
        expect(rows.first.clientScopeId, isNull);
        expect(rows.first.actionType, OfflineActionType.progress.id);
        expect(rows.first.viewOffset, 5000);
        expect(rows.first.duration, 10000);
        expect(rows.first.shouldMarkWatched, isFalse);
        expect(rows.first.syncAttempts, 0);
      });

      test('upsertProgressAction merges into the existing progress row', () async {
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          ratingKey: '42',
          viewOffset: 1000,
          duration: 10000,
          shouldMarkWatched: false,
        );
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          ratingKey: '42',
          viewOffset: 9500,
          duration: 10000,
          shouldMarkWatched: true,
        );

        final rows = await db.userDb.select(db.userDb.offlineWatchProgress).get();
        expect(rows, hasLength(1));
        expect(rows.first.viewOffset, 9500);
        expect(rows.first.shouldMarkWatched, isTrue);
      });

      test('upsertProgressAction keeps scoped Jellyfin users separate', () async {
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          clientScopeId: 'srv/user-a',
          ratingKey: '42',
          viewOffset: 1000,
          duration: 10000,
          shouldMarkWatched: false,
        );
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          clientScopeId: 'srv/user-b',
          ratingKey: '42',
          viewOffset: 9000,
          duration: 10000,
          shouldMarkWatched: true,
        );

        final rows = await (db.userDb.select(
          db.userDb.offlineWatchProgress,
        )..orderBy([(t) => OrderingTerm.asc(t.clientScopeId)])).get();
        expect(rows, hasLength(2));
        expect(rows.map((r) => r.clientScopeId), ['srv/user-a', 'srv/user-b']);
        expect(rows.map((r) => r.viewOffset), [1000, 9000]);
      });

      test('insertWatchAction (watched) clears prior progress + insert single row', () async {
        // Existing progress row for the same item
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          ratingKey: '42',
          viewOffset: 5000,
          duration: 10000,
          shouldMarkWatched: false,
        );

        await db.insertWatchAction(
          serverId: ServerId('srv'),
          ratingKey: '42',
          actionType: OfflineActionType.watched.id,
        );

        final rows = await db.userDb.select(db.userDb.offlineWatchProgress).get();
        expect(rows, hasLength(1));
        expect(rows.first.actionType, OfflineActionType.watched.id);
        expect(rows.first.viewOffset, isNull);
      });

      test('insertWatchAction clears only matching clientScopeId conflicts', () async {
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          clientScopeId: 'srv/user-a',
          ratingKey: '42',
          viewOffset: 1000,
          duration: 10000,
          shouldMarkWatched: false,
        );
        await db.upsertProgressAction(
          serverId: ServerId('srv'),
          clientScopeId: 'srv/user-b',
          ratingKey: '42',
          viewOffset: 2000,
          duration: 10000,
          shouldMarkWatched: false,
        );

        await db.insertWatchAction(
          serverId: ServerId('srv'),
          clientScopeId: 'srv/user-a',
          ratingKey: '42',
          actionType: OfflineActionType.watched.id,
        );

        final rows = await (db.userDb.select(
          db.userDb.offlineWatchProgress,
        )..orderBy([(t) => OrderingTerm.asc(t.clientScopeId), (t) => OrderingTerm.asc(t.actionType)])).get();
        expect(rows, hasLength(2));
        expect(rows.map((r) => (r.clientScopeId, r.actionType)).toList(), [
          ('srv/user-a', OfflineActionType.watched.id),
          ('srv/user-b', OfflineActionType.progress.id),
        ]);
      });

      test('getPendingWatchActions returns rows ordered by createdAt asc', () async {
        // Inject deterministic createdAt by raw inserts
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.watched.id,
                createdAt: now + 100,
                updatedAt: now + 100,
              ),
            );
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '2',
                globalKey: 's:2',
                actionType: OfflineActionType.watched.id,
                createdAt: now + 50,
                updatedAt: now + 50,
              ),
            );

        final pending = await db.getPendingWatchActions();
        expect(pending.map((p) => p.ratingKey).toList(), ['2', '1']);
      });

      test('adoptLegacyOfflineWatchActionsForProfile claims null-profile rows', () async {
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '1', actionType: OfflineActionType.watched.id);
        await db.insertWatchAction(
          profileId: 'profile-existing',
          serverId: ServerId('s'),
          ratingKey: '2',
          actionType: OfflineActionType.watched.id,
        );

        await db.adoptLegacyOfflineWatchActionsForProfile('profile-a');

        expect((await db.getPendingWatchActions(profileId: 'profile-a')).map((r) => r.ratingKey), ['1']);
        expect((await db.getPendingWatchActions(profileId: 'profile-existing')).map((r) => r.ratingKey), ['2']);
      });

      test('getPendingWatchActionsForServer filters by serverId', () async {
        await db.insertWatchAction(serverId: ServerId('a'), ratingKey: '1', actionType: OfflineActionType.watched.id);
        await db.insertWatchAction(serverId: ServerId('b'), ratingKey: '2', actionType: OfflineActionType.watched.id);
        await db.insertWatchAction(serverId: ServerId('a'), ratingKey: '3', actionType: OfflineActionType.unwatched.id);

        final aRows = await db.getPendingWatchActionsForServer(ServerId('a'));
        expect(aRows.map((r) => r.ratingKey).toSet(), {'1', '3'});

        final bRows = await db.getPendingWatchActionsForServer(ServerId('b'));
        expect(bRows.map((r) => r.ratingKey).toSet(), {'2'});
      });

      test('getLatestWatchAction picks the most recently updated row', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.progress.id,
                createdAt: now,
                updatedAt: now - 100,
              ),
            );
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.watched.id,
                createdAt: now,
                updatedAt: now + 50,
              ),
            );

        final latest = await db.getLatestWatchAction('s:1');
        expect(latest, isNotNull);
        expect(latest!.actionType, OfflineActionType.watched.id);
      });

      test('getLatestWatchAction returns null when no rows', () async {
        expect(await db.getLatestWatchAction('nope:nope'), isNull);
      });

      test('single and batched watch-action reads preserve newest-first ordering', () async {
        final oldestId = await insertAction(
          ratingKey: 'ordered',
          actionType: OfflineActionType.progress.id,
          updatedAt: 100,
        );
        final olderTieId = await insertAction(
          ratingKey: 'ordered',
          actionType: OfflineActionType.watched.id,
          updatedAt: 200,
        );
        final newerTieId = await insertAction(
          ratingKey: 'ordered',
          actionType: OfflineActionType.unwatched.id,
          updatedAt: 200,
        );
        final expectedIds = [newerTieId, olderTieId, oldestId];

        final single = await db.getWatchActionsForKey('s:ordered');
        final batched = await db.getWatchActionsForKeys({'s:ordered'});

        expect(single.map((action) => action.id), expectedIds);
        expect(batched['s:ordered']!.map((action) => action.id), expectedIds);
        expect((await db.getLatestWatchAction('s:ordered'))!.id, newerTieId);
        expect((await db.getLatestWatchActionsForKeys({'s:ordered'}))['s:ordered']!.id, newerTieId);
      });

      test('single and batched watch-action reads distinguish null and compound scopes', () async {
        final nullScopeId = await insertAction(
          ratingKey: 'scoped',
          actionType: OfflineActionType.unwatched.id,
          updatedAt: 100,
        );
        final compoundScopeId = await insertAction(
          ratingKey: 'scoped',
          clientScopeId: 's/user-a',
          actionType: OfflineActionType.watched.id,
          updatedAt: 200,
        );

        final singleNull = await db.getWatchActionsForKey('s:scoped', filterClientScope: true);
        final singleCompound = await db.getWatchActionsForKey(
          's:scoped',
          clientScopeId: 's/user-a',
          filterClientScope: true,
        );
        final batchedNull = await db.getWatchActionsForKeys(
          {'s:scoped'},
          clientScopeIdsByGlobalKey: {'s:scoped': null},
        );
        final batchedCompound = await db.getWatchActionsForKeys(
          {'s:scoped'},
          clientScopeIdsByGlobalKey: {'s:scoped': 's/user-a'},
        );

        expect(singleNull.map((action) => action.id), [nullScopeId]);
        expect(singleCompound.map((action) => action.id), [compoundScopeId]);
        expect(batchedNull['s:scoped']!.map((action) => action.id), [nullScopeId]);
        expect(batchedCompound['s:scoped']!.map((action) => action.id), [compoundScopeId]);
        expect((await db.getLatestWatchAction('s:scoped', filterClientScope: true))!.id, nullScopeId);
        expect(
          (await db.getLatestWatchAction('s:scoped', clientScopeId: 's/user-a', filterClientScope: true))!.id,
          compoundScopeId,
        );
        expect(
          (await db.getLatestWatchActionsForKeys(
            {'s:scoped'},
            clientScopeIdsByGlobalKey: {'s:scoped': null},
          ))['s:scoped']!.id,
          nullScopeId,
        );
        expect(
          (await db.getLatestWatchActionsForKeys(
            {'s:scoped'},
            clientScopeIdsByGlobalKey: {'s:scoped': 's/user-a'},
          ))['s:scoped']!.id,
          compoundScopeId,
        );
      });

      test('single and batched watch-action reads isolate profiles', () async {
        final profileAId = await insertAction(
          ratingKey: 'profiled',
          profileId: 'profile-a',
          actionType: OfflineActionType.unwatched.id,
          updatedAt: 100,
        );
        await insertAction(
          ratingKey: 'profiled',
          profileId: 'profile-b',
          actionType: OfflineActionType.watched.id,
          updatedAt: 200,
        );

        final single = await db.getWatchActionsForKey('s:profiled', profileId: 'profile-a', filterProfile: true);
        final batched = await db.getWatchActionsForKeys({'s:profiled'}, profileId: 'profile-a', filterProfile: true);

        expect(single.map((action) => action.id), [profileAId]);
        expect(batched['s:profiled']!.map((action) => action.id), [profileAId]);
        expect(
          (await db.getLatestWatchAction('s:profiled', profileId: 'profile-a', filterProfile: true))!.id,
          profileAId,
        );
        expect(
          (await db.getLatestWatchActionsForKeys(
            {'s:profiled'},
            profileId: 'profile-a',
            filterProfile: true,
          ))['s:profiled']!.id,
          profileAId,
        );
      });

      test('watch-action query values treat wildcard characters literally', () async {
        final exactId = await insertAction(
          serverId: 'server_%',
          ratingKey: 'item%_',
          profileId: 'profile_%',
          clientScopeId: 'server_%/user_1',
          actionType: OfflineActionType.watched.id,
          updatedAt: 100,
        );
        await insertAction(
          serverId: 'server_%',
          ratingKey: 'item%_',
          profileId: 'profile_abc',
          clientScopeId: 'server_%/user_1',
          actionType: OfflineActionType.unwatched.id,
          updatedAt: 400,
        );
        await insertAction(
          serverId: 'server_%',
          ratingKey: 'item%_',
          profileId: 'profile_%',
          clientScopeId: 'server_abc/user_a',
          actionType: OfflineActionType.unwatched.id,
          updatedAt: 300,
        );
        await insertAction(
          serverId: 'server_abc',
          ratingKey: 'itemZZZx',
          profileId: 'profile_%',
          clientScopeId: 'server_%/user_1',
          actionType: OfflineActionType.unwatched.id,
          updatedAt: 200,
        );
        const globalKey = 'server_%:item%_';
        const scopes = {globalKey: 'server_%/user_1'};

        final single = await db.getWatchActionsForKey(
          globalKey,
          profileId: 'profile_%',
          filterProfile: true,
          clientScopeId: 'server_%/user_1',
          filterClientScope: true,
        );
        final batched = await db.getWatchActionsForKeys(
          {globalKey},
          profileId: 'profile_%',
          filterProfile: true,
          clientScopeIdsByGlobalKey: scopes,
        );

        expect(single.map((action) => action.id), [exactId]);
        expect(single.single.serverId, 'server_%');
        expect(single.single.ratingKey, 'item%_');
        expect(batched[globalKey]!.map((action) => action.id), [exactId]);
        expect(
          (await db.getLatestWatchAction(
            globalKey,
            profileId: 'profile_%',
            filterProfile: true,
            clientScopeId: 'server_%/user_1',
            filterClientScope: true,
          ))!.id,
          exactId,
        );
        expect(
          (await db.getLatestWatchActionsForKeys(
            {globalKey},
            profileId: 'profile_%',
            filterProfile: true,
            clientScopeIdsByGlobalKey: scopes,
          ))[globalKey]!.id,
          exactId,
        );
      });

      test('getLatestWatchActionsForKeys batches lookups, latest per key', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.progress.id,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.watched.id,
                createdAt: now,
                updatedAt: now + 100,
              ),
            );
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                ratingKey: '2',
                globalKey: 's:2',
                actionType: OfflineActionType.unwatched.id,
                createdAt: now,
                updatedAt: now,
              ),
            );

        final result = await db.getLatestWatchActionsForKeys({'s:1', 's:2', 's:3-missing'});
        expect(result.keys.toSet(), {'s:1', 's:2'});
        expect(result['s:1']!.actionType, OfflineActionType.watched.id);
        expect(result['s:2']!.actionType, OfflineActionType.unwatched.id);
      });

      test('getLatestWatchActionsForKeys filters by expected clientScopeId', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 'jf',
                clientScopeId: const Value('jf/user-a'),
                ratingKey: '1',
                globalKey: 'jf:1',
                actionType: OfflineActionType.unwatched.id,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 'jf',
                clientScopeId: const Value('jf/user-b'),
                ratingKey: '1',
                globalKey: 'jf:1',
                actionType: OfflineActionType.watched.id,
                createdAt: now,
                updatedAt: now + 100,
              ),
            );

        final userA = await db.getLatestWatchActionsForKeys({'jf:1'}, clientScopeIdsByGlobalKey: {'jf:1': 'jf/user-a'});
        final userB = await db.getLatestWatchActionsForKeys({'jf:1'}, clientScopeIdsByGlobalKey: {'jf:1': 'jf/user-b'});

        expect(userA['jf:1']!.actionType, OfflineActionType.unwatched.id);
        expect(userB['jf:1']!.actionType, OfflineActionType.watched.id);
      });

      test('getLatestWatchActionsForKeys filters by profile when requested', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                profileId: const Value('profile-a'),
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.unwatched.id,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db.userDb
            .into(db.userDb.offlineWatchProgress)
            .insert(
              OfflineWatchProgressCompanion.insert(
                serverId: 's',
                profileId: const Value('profile-b'),
                ratingKey: '1',
                globalKey: 's:1',
                actionType: OfflineActionType.watched.id,
                createdAt: now,
                updatedAt: now + 100,
              ),
            );

        final profileA = await db.getLatestWatchActionsForKeys({'s:1'}, profileId: 'profile-a', filterProfile: true);
        final profileB = await db.getLatestWatchActionsForKeys({'s:1'}, profileId: 'profile-b', filterProfile: true);
        final globalLatest = await db.getLatestWatchActionsForKeys({'s:1'});

        expect(profileA['s:1']!.actionType, OfflineActionType.unwatched.id);
        expect(profileB['s:1']!.actionType, OfflineActionType.watched.id);
        expect(globalLatest['s:1']!.actionType, OfflineActionType.watched.id);
      });

      test('getLatestWatchActionsForKeys with empty input returns empty map (no query)', () async {
        expect(await db.getLatestWatchActionsForKeys({}), isEmpty);
      });

      test('updateSyncAttemptIfUnchanged increments syncAttempts and stores lastError', () async {
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '1', actionType: OfflineActionType.watched.id);
        final inserted = (await db.userDb.select(db.userDb.offlineWatchProgress).get()).single;

        expect(await db.updateSyncAttemptIfUnchanged(inserted.id, inserted.updatedAt, 'boom'), isTrue);
        var row = (await db.userDb.select(db.userDb.offlineWatchProgress).get()).single;
        expect(row.syncAttempts, 1);
        expect(row.lastError, 'boom');

        expect(await db.updateSyncAttemptIfUnchanged(row.id, row.updatedAt, null), isTrue);
        row = (await db.userDb.select(db.userDb.offlineWatchProgress).get()).single;
        expect(row.syncAttempts, 2);
        expect(row.lastError, isNull);
      });

      test('updateSyncAttemptIfUnchanged is a no-op when id does not exist', () async {
        expect(await db.updateSyncAttemptIfUnchanged(999, 0, 'irrelevant'), isFalse);
        expect(await db.userDb.select(db.userDb.offlineWatchProgress).get(), isEmpty);
      });

      test('deleteWatchActionIfUnchanged removes only the matching row', () async {
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '1', actionType: OfflineActionType.watched.id);
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '2', actionType: OfflineActionType.watched.id);
        final rows = await db.userDb.select(db.userDb.offlineWatchProgress).get();
        expect(rows, hasLength(2));

        expect(await db.deleteWatchActionIfUnchanged(rows.first.id, rows.first.updatedAt), isTrue);
        expect(await db.userDb.select(db.userDb.offlineWatchProgress).get(), hasLength(1));
      });

      test('getPendingSyncCount counts every row', () async {
        expect(await db.getPendingSyncCount(), 0);

        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '1', actionType: OfflineActionType.watched.id);
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '2', actionType: OfflineActionType.unwatched.id);
        expect(await db.getPendingSyncCount(), 2);
      });

      test('clearAllWatchActions empties the table', () async {
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '1', actionType: OfflineActionType.watched.id);
        await db.insertWatchAction(serverId: ServerId('s'), ratingKey: '2', actionType: OfflineActionType.unwatched.id);

        await db.clearAllWatchActions();
        expect(await db.userDb.select(db.userDb.offlineWatchProgress).get(), isEmpty);
      });
    });
  }

  void _registerSyncRulesTests() {
    group('SyncRules', () {
      test('insertSyncRule + getSyncRules round-trip with defaults', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );

        final rules = await db.getSyncRules();
        expect(rules, hasLength(1));
        expect(rules.first.targetType, 'show');
        expect(rules.first.profileId, '');
        expect(rules.first.episodeCount, 5);
        expect(rules.first.enabled, isTrue); // default
        expect(rules.first.downloadFilter, 'unwatched'); // default
        expect(rules.first.mediaIndex, 0); // default
        expect(rules.first.includeSpecials, isTrue); // default
        expect(rules.first.lastExecutedAt, isNull);
      });

      test('insertSyncRule upserts on the UNIQUE globalKey instead of crashing', () async {
        // The auto-incremented primary key never collides, so a duplicate
        // globalKey would fail the UNIQUE constraint with a vanilla
        // `insertOnConflictUpdate`. The helper drives the upsert off
        // [globalKey] so re-creating a rule for the same target updates the
        // existing row rather than throwing.
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'season',
          episodeCount: 99,
          downloadFilter: 'all',
          includeSpecials: false,
        );

        final rules = await db.getSyncRules();
        expect(rules, hasLength(1));
        expect(rules.first.targetType, 'season');
        expect(rules.first.episodeCount, 99);
        expect(rules.first.downloadFilter, 'all');
        expect(rules.first.includeSpecials, isFalse);
      });

      test('insertSyncRule allows the same server item for different profiles', () async {
        await db.insertSyncRule(
          profileId: 'profile-a',
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'profile-a|srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.insertSyncRule(
          profileId: 'profile-b',
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'profile-b|srv:10',
          targetType: 'show',
          episodeCount: 9,
        );

        expect(await db.getSyncRules(profileId: 'profile-a'), hasLength(1));
        expect((await db.getSyncRules(profileId: 'profile-a')).single.episodeCount, 5);
        expect(await db.getSyncRules(profileId: 'profile-b'), hasLength(1));
        expect((await db.getSyncRules(profileId: 'profile-b')).single.episodeCount, 9);
      });

      test('insertSyncRule preserves enabled + lastExecutedAt across upserts', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.updateSyncRuleEnabled('srv:10', false);
        await db.completeSyncRuleExecution('srv:10');
        final firstRun = (await db.getSyncRule('srv:10'))!;

        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 8,
        );
        final afterUpsert = (await db.getSyncRule('srv:10'))!;
        expect(afterUpsert.episodeCount, 8);
        expect(afterUpsert.enabled, isFalse, reason: 'upsert should preserve disabled flag');
        expect(afterUpsert.lastExecutedAt, firstRun.lastExecutedAt);
      });

      test('getSyncRule returns the matching rule or null', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        expect(await db.getSyncRule('srv:10'), isNotNull);
        expect(await db.getSyncRule('srv:nope'), isNull);
      });

      test('updateSyncRuleCount mutates only the count', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.updateSyncRuleOptions((await db.getSyncRule('srv:10'))!, episodeCount: 12, checkCurrent: () {});

        final rule = await db.getSyncRule('srv:10');
        expect(rule!.episodeCount, 12);
        expect(rule.targetType, 'show'); // unchanged
      });

      test('updateSyncRuleFilter mutates the filter', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.updateSyncRuleOptions((await db.getSyncRule('srv:10'))!, downloadFilter: 'all', checkCurrent: () {});

        final rule = await db.getSyncRule('srv:10');
        expect(rule!.downloadFilter, 'all');
      });

      test('updateSyncRuleEnabled toggles enabled', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.updateSyncRuleEnabled('srv:10', false);
        expect((await db.getSyncRule('srv:10'))!.enabled, isFalse);

        await db.updateSyncRuleEnabled('srv:10', true);
        expect((await db.getSyncRule('srv:10'))!.enabled, isTrue);
      });

      test('completeSyncRuleExecution writes a timestamp and marks links initialized', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        final before = DateTime.now().millisecondsSinceEpoch;
        await db.completeSyncRuleExecution('srv:10');
        final after = DateTime.now().millisecondsSinceEpoch;

        final rule = await db.getSyncRule('srv:10');
        expect(rule!.lastExecutedAt, isNotNull);
        expect(rule.lastExecutedAt! >= before, isTrue);
        expect(rule.lastExecutedAt! <= after, isTrue);
        expect(rule.downloadLinksInitialized, isTrue);
      });

      test('deleteSyncRule removes the matching row', () async {
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '10',
          globalKey: 'srv:10',
          targetType: 'show',
          episodeCount: 5,
        );
        await db.insertSyncRule(
          serverId: ServerId('srv'),
          ratingKey: '11',
          globalKey: 'srv:11',
          targetType: 'show',
          episodeCount: 5,
        );

        await db.deleteSyncRule('srv:10');

        final remaining = await db.getSyncRules();
        expect(remaining, hasLength(1));
        expect(remaining.first.globalKey, 'srv:11');
      });
      test('exclusive sync download keys preserve downloads covered by another rule', () async {
        Future<SyncRuleItem> insertRule(String profileId, String id) async {
          final globalKey = '$profileId|srv:$id';
          await db.insertSyncRule(
            profileId: profileId,
            serverId: ServerId('srv'),
            ratingKey: id,
            globalKey: globalKey,
            targetType: 'playlist',
            episodeCount: 0,
          );
          return (await db.getSyncRule(globalKey))!;
        }

        Future<void> insertOwnedDownload(String id, List<String> profileIds) async {
          final globalKey = 'srv:$id';
          await db.insertDownload(
            serverId: ServerId('srv'),
            ratingKey: id,
            globalKey: globalKey,
            type: 'episode',
            status: DownloadStatus.completed.index,
          );
          for (final profileId in profileIds) {
            await db.addDownloadOwner(profileId: profileId, globalKey: globalKey);
          }
        }

        final target = await insertRule('profile-a', 'playlist-a');
        final sibling = await insertRule('profile-a', 'playlist-b');
        final otherProfile = await insertRule('profile-b', 'playlist-c');
        await insertOwnedDownload('exclusive', ['profile-a']);
        await insertOwnedDownload('sibling-shared', ['profile-a']);
        await insertOwnedDownload('profile-shared', ['profile-a', 'profile-b']);

        await db.associateSyncRuleDownload(target, 'srv:exclusive');
        await db.associateSyncRuleDownload(target, 'srv:sibling-shared');
        await db.associateSyncRuleDownload(target, 'srv:profile-shared');
        await db.associateSyncRuleDownload(sibling, 'srv:sibling-shared');
        await db.associateSyncRuleDownload(otherProfile, 'srv:profile-shared');

        expect(
          await db.getExclusiveSyncRuleDownloadKeys(target),
          unorderedEquals(['srv:exclusive', 'srv:profile-shared']),
        );

        await db.removeDownloadOwner(profileId: 'profile-a', globalKey: 'srv:profile-shared');
        expect(await db.getSyncRuleDownloadLinks(otherProfile.id), hasLength(1));
      });
    });
  }
}
