import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../media/ids.dart';
import '../services/base_shared_preferences_service.dart';
import '../services/credential_vault.dart';
import '../utils/app_logger.dart';
import '../utils/global_key_utils.dart';
import '../utils/serial_future_queue.dart';
import 'tvos_database_recovery_store.dart';
import 'user_tables.dart';

export 'user_tables.dart';

part 'user_database.g.dart';

/// Action queued in the offline watch-progress sync table. The serialized
/// form ([id]) is what gets persisted in [OfflineWatchProgress.actionType];
/// keep these strings stable across renames so existing rows resolve.
enum OfflineActionType {
  progress,
  watched,
  unwatched;

  /// Stable string id used for persistence. Survives an enum-name rename
  /// (e.g. `progress` → `inProgress`) — `.name` would corrupt every row.
  String get id => switch (this) {
    OfflineActionType.progress => 'progress',
    OfflineActionType.watched => 'watched',
    OfflineActionType.unwatched => 'unwatched',
  };
}

final class UserDatabaseBootstrap {
  const UserDatabaseBootstrap({required this.database, required this.recoveryOutcome});

  final UserDatabase database;
  final TvosDatabaseRecoveryOutcome recoveryOutcome;
}

/// Independent WAL SQLite database (`ttplay_user.db`) owning all durable
/// user-scoped state: watch history truth, user lists, synced KV preferences,
/// personal sync outbox, external server connections, profiles, offline watch
/// queue, music sessions, and session/LAN metadata.
///
/// Lifecycle is strictly decoupled from `ttplay_library.db` + `ttplay_scan.db`:
/// wiping or upgrading the library/scan databases never deletes or invalidates
/// [UserDatabase], and catalog projections are rebuilt unidirectionally from it.
@DriftDatabase(
  tables: [
    Connections,
    Profiles,
    ProfileConnections,
    OfflineWatchProgress,
    MusicSessions,
    SyncMetadata,
    UserWatchStates,
    UserLists,
    UserListEntries,
    UserKvEntries,
    UserSyncOutbox,
    UserWatchRevisions,
    UserStateMeta,
  ],
)
class UserDatabase extends _$UserDatabase {
  UserDatabase._(super.e, this._recoveryStore);

  @visibleForTesting
  UserDatabase.forTesting(QueryExecutor executor, {TvosDatabaseRecoveryStore? recoveryStore})
    : this._(executor, recoveryStore);

  static const String guestScope = 'guest';
  static const String metaActiveScope = 'active_scope';
  static const String metaGuestImportOwner = 'guest_import_owner';
  static const String metaProjectionRev = 'projection_rev';
  static const String metaKnownScopePrefix = 'known_scope:';
  static const String metaCloudSeqPrefix = 'cloud_projection_seq:';

  final TvosDatabaseRecoveryStore? _recoveryStore;
  static final Object _durabilityZoneKey = Object();
  static final Object _postCommitHooksZoneKey = Object();
  static final SerialFutureQueue _tvosRecoveryQueue = SerialFutureQueue();

  /// Runs [action] inside a [UserDatabase] transaction and executes any
  /// cross-database side effects registered via [runAfterCommit] ONLY after
  /// the transaction commits cleanly (never while holding the transaction lock,
  /// and never if the transaction rolls back).
  Future<T> runAtomicWithPostCommit<T>(Future<T> Function() action) async {
    final hooks = <Future<void> Function()>[];
    final result = await runZoned(
      () => transaction(action),
      zoneValues: {_postCommitHooksZoneKey: hooks},
    );
    for (final hook in hooks) {
      await hook();
    }
    return result;
  }

  /// Runs [effect] immediately unless currently inside [runAtomicWithPostCommit],
  /// in which case it is deferred until the outer [UserDatabase] transaction
  /// commits.
  Future<void> runAfterCommit(Future<void> Function() effect) async {
    final hooks = Zone.current[_postCommitHooksZoneKey] as List<Future<void> Function()>?;
    if (hooks != null) {
      hooks.add(effect);
      return;
    }
    await effect();
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onCreate: (m) async {
      await transaction(() async {
        final version = (await customSelect('PRAGMA user_version').getSingle()).read<int>('user_version');
        if (version == schemaVersion) return;
        await m.createAll();
        await customStatement('PRAGMA user_version = $schemaVersion');
      });
    },
    onUpgrade: (_, from, to) async => throw StateError('用户数据库为 v$from，客户端需要 v$to。请先备份并离线转换资料。'),
  );

  /// Opens the independent user database in WAL mode and reconciles tvOS
  /// durability snapshots for identity and pending offline watch actions.
  static Future<UserDatabaseBootstrap> open({
    required File databaseFile,
    bool isTvos = const bool.fromEnvironment('TVOS_BUILD'),
    SharedPreferencesWithCache? preferences,
    QueryExecutor Function(File file)? executorFactory,
    TvosDatabaseRecoveryStore? recoveryStore,
    TvosDatabaseRecoveryPriorInstallEvidence? priorInstallEvidence,
  }) async {
    if (!await databaseFile.parent.exists()) {
      await databaseFile.parent.create(recursive: true);
    }

    final databaseExisted = await databaseFile.exists();
    if (!databaseExisted) {
      await _removeOrphanedUserSidecars(databaseFile);
    }

    final prefs = preferences ?? await BaseSharedPreferencesService.sharedCache();
    final store = recoveryStore ?? TvosDatabaseRecoveryStore(prefs, isTvos: isTvos);
    final database = UserDatabase._((executorFactory ?? _createUserNativeDatabase)(databaseFile), store);
    try {
      if (!isTvos) {
        await database.customSelect('SELECT 1').get();
      }
      final outcome = await _tvosRecoveryQueue.run(
        () => store.reconcile(
          databaseExisted: databaseExisted,
          readIdentity: database._readProtectedIdentityRecoveryRows,
          readPending: database._readPendingRecoveryRows,
          restore: database._restoreRecoverySnapshot,
          hasPriorInstallEvidence:
              priorInstallEvidence ??
              () async {
                return (prefs.getString('active_app_profile_id')?.isNotEmpty ?? false) ||
                    (prefs.getBool('profile_migration_v1_done') ?? false) ||
                    (prefs.getString('credential_vault_key_v1')?.isNotEmpty ?? false);
              },
        ),
      );
      return UserDatabaseBootstrap(database: database, recoveryOutcome: outcome);
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  // ===========================================================================
  // Active scope, projection revision & metadata
  // ===========================================================================

  Future<String?> getMeta(String key) async {
    final row = await (select(userStateMeta)..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setMeta(String key, String value) async {
    await into(userStateMeta).insertOnConflictUpdate(UserStateMetaCompanion.insert(key: key, value: value));
  }

  Future<void> deleteMeta(String key) async {
    await (delete(userStateMeta)..where((t) => t.key.equals(key))).go();
  }

  /// Active account scope (`'guest'` when no account has ever been activated,
  /// or the currently bound/cached member scope).
  Future<String> activeScope() async {
    final stored = (await getMeta(metaActiveScope))?.trim();
    return (stored == null || stored.isEmpty) ? guestScope : stored;
  }

  /// Returns the bound member scope when an account is active, or `null` when
  /// still in pure guest mode.
  Future<String?> activeMemberScope() async {
    final stored = (await getMeta(metaActiveScope))?.trim();
    if (stored == null || stored.isEmpty || stored == guestScope) return null;
    return stored;
  }

  /// Updates the active scope and marks it known. Must be called inside a
  /// transaction or standalone. Bumps `projection_rev`.
  Future<int> setActiveScope(String scope) async {
    final normalized = scope.trim().isEmpty ? guestScope : scope.trim();
    if (normalized == guestScope) {
      await deleteMeta(metaActiveScope);
    } else {
      await setMeta(metaActiveScope, normalized);
    }
    await markScopeKnown(normalized);
    return bumpProjectionRev();
  }

  Future<void> markScopeKnown(String scope) => setMeta('$metaKnownScopePrefix$scope', '1');

  Future<bool> hasScope(String scope) async => (await getMeta('$metaKnownScopePrefix$scope')) != null;

  Future<bool> hasAnyMemberScope() async {
    final row = await customSelect(
      "SELECT 1 FROM user_state_meta WHERE key GLOB '$metaKnownScopePrefix*' AND key != '$metaKnownScopePrefix$guestScope' LIMIT 1",
    ).getSingleOrNull();
    return row != null;
  }

  Future<String?> guestImportOwner() => getMeta(metaGuestImportOwner);

  Future<String> claimGuestImportOwner(String scope) async {
    final existing = await guestImportOwner();
    if (existing != null && existing.isNotEmpty) return existing;
    await into(userStateMeta).insert(
      UserStateMetaCompanion.insert(key: metaGuestImportOwner, value: scope),
      mode: InsertMode.insertOrIgnore,
    );
    return (await guestImportOwner()) ?? scope;
  }

  Future<int> projectionRev() async {
    final raw = await getMeta(metaProjectionRev);
    return int.tryParse(raw ?? '') ?? 0;
  }

  /// Atomically increments and returns the monotonic projection revision.
  Future<int> bumpProjectionRev() async {
    final next = (await projectionRev()) + 1;
    await setMeta(metaProjectionRev, '$next');
    return next;
  }

  /// Copies guest personal truth into [memberScope] on first login while
  /// preserving the original `'guest'` rows intact for offline/guest fallback.
  /// Moves queued guest outbox mutations into [memberScope].
  Future<int> importGuestToMember(String memberScope) async {
    if (memberScope == guestScope) return projectionRev();
    return transaction(() async {
      await customStatement(
        '''INSERT OR IGNORE INTO user_watch_states(
          scope,state_key,source,kind,provider,external_id,season_number,episode_number,
          position_ms,duration_ms,watched,play_count,last_played_at,favorite,hidden_from_continue,updated_at)
        SELECT ?,state_key,source,kind,provider,external_id,season_number,episode_number,
          position_ms,duration_ms,watched,play_count,last_played_at,favorite,hidden_from_continue,updated_at
        FROM user_watch_states WHERE scope=?''',
        [memberScope, guestScope],
      );
      await customStatement(
        '''INSERT OR IGNORE INTO user_lists(scope,id,kind,title,summary,poster_source,created_at,updated_at)
        SELECT ?,id,kind,title,summary,poster_source,created_at,updated_at
        FROM user_lists WHERE scope=?''',
        [memberScope, guestScope],
      );
      await customStatement(
        '''INSERT OR IGNORE INTO user_list_entries(
          scope,list_id,entry_key,work_key,season_number,episode_number,sort_order,added_at)
        SELECT ?,list_id,entry_key,work_key,season_number,episode_number,sort_order,added_at
        FROM user_list_entries WHERE scope=?''',
        [memberScope, guestScope],
      );
      await customStatement(
        '''INSERT OR IGNORE INTO user_kv_entries(
          scope,sync_scope,namespace,item_key,work_key,value_json,updated_at)
        SELECT ?,sync_scope,namespace,item_key,work_key,value_json,updated_at
        FROM user_kv_entries WHERE scope=?''',
        [memberScope, guestScope],
      );
      await customStatement(
        '''INSERT OR IGNORE INTO user_sync_outbox(scope,kind,k,op,body,base_rev,failure)
        SELECT ?,kind,k,op,body,0,NULL FROM user_sync_outbox WHERE scope=?''',
        [memberScope, guestScope],
      );
      await customStatement('DELETE FROM user_sync_outbox WHERE scope=?', [guestScope]);
      await markScopeKnown(guestScope);
      await markScopeKnown(memberScope);
      return bumpProjectionRev();
    });
  }

  /// Encrypts or unlocks queued outbound mutations for [scope] when switching
  /// away from or returning to a member scope.
  Future<void> protectPendingOutbox(String scope, {required bool lock}) async {
    if (scope == guestScope) return;
    final rows = await (select(userSyncOutbox)..where((t) => t.scope.equals(scope))).get();
    for (final row in rows) {
      if (CredentialVault.isProtected(row.body) == lock) continue;
      final value = lock ? await CredentialVault.protect(row.body) : await CredentialVault.reveal(row.body);
      if (value == null) throw StateError('本机待传记录无法解锁');
      await (update(userSyncOutbox)
            ..where((t) => t.scope.equals(scope) & t.kind.equals(row.kind) & t.k.equals(row.k) & t.op.equals(row.op)))
          .write(UserSyncOutboxCompanion(body: Value(value)));
    }
  }

  // ===========================================================================
  // tvOS recovery & durable mutations (Connections, Profiles, OfflineWatchProgress)
  // ===========================================================================

  Future<T> runIdentityMutation<T>(Future<T> Function() mutation) {
    return _runDurableMutation(TvosDatabaseRecoveryGroup.identity, mutation);
  }

  Future<void> acknowledgeTvosDatabaseRecoveryRequired() {
    final store = _recoveryStore;
    if (store == null || !store.isTvos) return Future<void>.value();

    return _tvosRecoveryQueue.run(
      () => store.acknowledgeRecoveryRequired(
        readIdentity: _readProtectedIdentityRecoveryRows,
        readPending: _readPendingRecoveryRows,
      ),
    );
  }

  Future<T> _runPendingMutation<T>(Future<T> Function() mutation) {
    return _runDurableMutation(TvosDatabaseRecoveryGroup.pending, mutation);
  }

  Future<T> _runDurableMutation<T>(TvosDatabaseRecoveryGroup group, Future<T> Function() mutation) {
    final store = _recoveryStore;
    if (store == null || !store.isTvos) return mutation();
    if (Zone.current[_durabilityZoneKey] == this) return mutation();

    return _tvosRecoveryQueue.run(
      () => runZoned(
        () => store.runDurableMutation(
          group: group,
          mutation: mutation,
          readIdentity: _readProtectedIdentityRecoveryRows,
          readPending: _readPendingRecoveryRows,
        ),
        zoneValues: {_durabilityZoneKey: this},
      ),
    );
  }

  Future<Map<String, Object?>> _readProtectedIdentityRecoveryRows() async {
    await _migrateLegacyCredentialsBeforeRecoverySnapshot();
    return _readIdentityRecoveryRows();
  }

  Future<void> _migrateLegacyCredentialsBeforeRecoverySnapshot() async {
    final connectionUpdates = <(String, String)>[];
    for (final row in await select(connections).get()) {
      final decoded = jsonDecode(row.configJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid connection configuration');
      }
      if (!_containsPlaintextConnectionCredential(row.kind, decoded)) continue;
      final protected = await CredentialVault.protectConnectionConfig(row.kind, decoded);
      connectionUpdates.add((row.id, jsonEncode(protected)));
    }

    final tokenUpdates = <(String, String, String)>[];
    for (final row in await select(profileConnections).get()) {
      if (row.userToken.isEmpty || CredentialVault.isProtected(row.userToken)) continue;
      tokenUpdates.add((row.profileId, row.connectionId, await CredentialVault.protect(row.userToken)));
    }
    if (connectionUpdates.isEmpty && tokenUpdates.isEmpty) return;

    await transaction(() async {
      for (final (id, configJson) in connectionUpdates) {
        await (update(
          connections,
        )..where((table) => table.id.equals(id))).write(ConnectionsCompanion(configJson: Value(configJson)));
      }
      for (final (profileId, connectionId, token) in tokenUpdates) {
        await (update(profileConnections)
              ..where((table) => table.profileId.equals(profileId) & table.connectionId.equals(connectionId)))
            .write(ProfileConnectionsCompanion(userToken: Value(token)));
      }
    });
  }

  static bool _containsPlaintextConnectionCredential(String kind, Map<String, dynamic> config) {
    bool isPlaintext(Object? value) => value is String && value.isNotEmpty && !CredentialVault.isProtected(value);

    if (kind == 'jellyfin' || kind == 'emby') return isPlaintext(config['accessToken']);
    if (kind != 'plex') return false;
    if (isPlaintext(config['accountToken'])) return true;
    final servers = config['servers'];
    return servers is List && servers.any((server) => server is Map && isPlaintext(server['accessToken']));
  }

  Future<Map<String, Object?>> _readIdentityRecoveryRows() async {
    final connectionRows = await (select(connections)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    final profileRows = await (select(profiles)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    final joinRows = await (select(
      profileConnections,
    )..orderBy([(t) => OrderingTerm.asc(t.profileId), (t) => OrderingTerm.asc(t.connectionId)])).get();
    return {
      'connections': [for (final row in connectionRows) row.toJson()],
      'profiles': [for (final row in profileRows) row.toJson()],
      'profileConnections': [for (final row in joinRows) row.toJson()],
    };
  }

  Future<Map<String, Object?>> _readPendingRecoveryRows() async {
    final rows = await (select(offlineWatchProgress)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    return {
      'offlineWatchProgress': [for (final row in rows) row.toJson()],
    };
  }

  Future<void> _restoreRecoverySnapshot(TvosDatabaseRecoverySnapshot snapshot) async {
    final connectionRows = _decodeRecoveryRows(snapshot.identity, 'connections', ConnectionRow.fromJson);
    final profileRows = _decodeRecoveryRows(snapshot.identity, 'profiles', ProfileRow.fromJson);
    final joinRows = _decodeRecoveryRows(snapshot.identity, 'profileConnections', ProfileConnectionRow.fromJson);
    final pendingRows = _decodeRecoveryRows(
      snapshot.pending,
      'offlineWatchProgress',
      OfflineWatchProgressItem.fromJson,
    );

    for (var index = 0; index < connectionRows.length; index++) {
      final row = connectionRows[index];
      final decoded = jsonDecode(row.configJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid connection configuration');
      }
      if (_containsPlaintextConnectionCredential(row.kind, decoded)) {
        connectionRows[index] = row.copyWith(
          configJson: jsonEncode(await CredentialVault.protectConnectionConfig(row.kind, decoded)),
        );
      }
    }
    for (var index = 0; index < joinRows.length; index++) {
      final row = joinRows[index];
      if (row.userToken.isNotEmpty && !CredentialVault.isProtected(row.userToken)) {
        joinRows[index] = row.copyWith(userToken: await CredentialVault.protect(row.userToken));
      }
    }

    await transaction(() async {
      await delete(profileConnections).go();
      await delete(profiles).go();
      await delete(connections).go();
      await delete(offlineWatchProgress).go();
      for (final row in connectionRows) {
        await into(connections).insert(row.toCompanion(false));
      }
      for (final row in profileRows) {
        await into(profiles).insert(row.toCompanion(false));
      }
      for (final row in joinRows) {
        await into(profileConnections).insert(row.toCompanion(false));
      }
      for (final row in pendingRows) {
        await into(offlineWatchProgress).insert(row.toCompanion(false));
      }
    });
  }

  static const Map<String, Set<String>> _retiredRecoveryColumns = {
    'connections': {'isDefault'},
  };

  static List<T> _decodeRecoveryRows<T extends DataClass>(
    Map<String, Object?> group,
    String key,
    T Function(Map<String, dynamic> json) fromJson,
  ) {
    final value = group[key];
    if (value is! List) throw _invalidRecoveryImage;
    final retired = _retiredRecoveryColumns[key];
    return [
      for (final row in value)
        if (row is Map<String, dynamic>)
          _decodeRecoveryRow(
            retired == null
                ? row
                : {
                    for (final entry in row.entries)
                      if (!retired.contains(entry.key)) entry.key: entry.value,
                  },
            fromJson,
          )
        else
          throw _invalidRecoveryImage,
    ];
  }

  static T _decodeRecoveryRow<T extends DataClass>(
    Map<String, dynamic> row,
    T Function(Map<String, dynamic> json) fromJson,
  ) {
    final T decoded;
    try {
      decoded = fromJson(row);
    } catch (_) {
      throw _invalidRecoveryImage;
    }
    if (!mapEquals(decoded.toJson(), row)) throw _invalidRecoveryImage;
    return decoded;
  }

  static const FormatException _invalidRecoveryImage = FormatException('Invalid tvOS database recovery image');

  // ===========================================================================
  // Offline watch progress queue (Plex / Jellyfin / Emby)
  // ===========================================================================

  Expression<bool> _nullableTextPredicate(GeneratedColumn<String> column, String? value) {
    return value == null ? column.isNull() : column.equals(value);
  }

  Future<List<OfflineWatchProgressItem>> getPendingWatchActions({String? profileId}) {
    final query = select(offlineWatchProgress)..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    if (profileId != null) {
      query.where((t) => t.profileId.equals(profileId));
    }
    return query.get();
  }

  Future<void> adoptLegacyOfflineWatchActionsForProfile(String profileId) async {
    if (profileId.isEmpty) return;
    await _runPendingMutation(
      () => (update(
        offlineWatchProgress,
      )..where((t) => t.profileId.isNull())).write(OfflineWatchProgressCompanion(profileId: Value(profileId))),
    );
  }

  @visibleForTesting
  Future<List<OfflineWatchProgressItem>> getPendingWatchActionsForServer(ServerId serverId, {String? profileId}) {
    return (select(offlineWatchProgress)
          ..where(
            (t) =>
                t.serverId.equals(serverId) &
                (profileId == null ? const Constant(true) : t.profileId.equals(profileId)),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  SimpleSelectStatement<$OfflineWatchProgressTable, OfflineWatchProgressItem> _watchActionsQuery(
    Expression<bool> Function($OfflineWatchProgressTable table) matchesKey, {
    String? profileId,
    bool filterProfile = false,
    String? clientScopeId,
    bool filterClientScope = false,
  }) {
    return select(offlineWatchProgress)
      ..where(
        (t) =>
            matchesKey(t) &
            (filterProfile ? _nullableTextPredicate(t.profileId, profileId) : const Constant(true)) &
            (filterClientScope ? _nullableTextPredicate(t.clientScopeId, clientScopeId) : const Constant(true)),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt), (t) => OrderingTerm.desc(t.id)]);
  }

  @visibleForTesting
  Future<OfflineWatchProgressItem?> getLatestWatchAction(
    String globalKey, {
    String? profileId,
    bool filterProfile = false,
    String? clientScopeId,
    bool filterClientScope = false,
  }) {
    return (_watchActionsQuery(
      (t) => t.globalKey.equals(globalKey),
      profileId: profileId,
      filterProfile: filterProfile,
      clientScopeId: clientScopeId,
      filterClientScope: filterClientScope,
    )..limit(1)).getSingleOrNull();
  }

  Future<List<OfflineWatchProgressItem>> getWatchActionsForKey(
    String globalKey, {
    String? profileId,
    bool filterProfile = false,
    String? clientScopeId,
    bool filterClientScope = false,
  }) {
    return _watchActionsQuery(
      (t) => t.globalKey.equals(globalKey),
      profileId: profileId,
      filterProfile: filterProfile,
      clientScopeId: clientScopeId,
      filterClientScope: filterClientScope,
    ).get();
  }

  Future<Map<String, List<OfflineWatchProgressItem>>> getWatchActionsForKeys(
    Set<String> globalKeys, {
    String? profileId,
    bool filterProfile = false,
    Map<String, String?>? clientScopeIdsByGlobalKey,
  }) async {
    if (globalKeys.isEmpty) return const {};
    final rows = await _watchActionsQuery(
      (t) => t.globalKey.isIn(globalKeys),
      profileId: profileId,
      filterProfile: filterProfile,
    ).get();

    final result = <String, List<OfflineWatchProgressItem>>{};
    for (final action in rows) {
      if (clientScopeIdsByGlobalKey != null && clientScopeIdsByGlobalKey.containsKey(action.globalKey)) {
        final expectedScope = clientScopeIdsByGlobalKey[action.globalKey];
        if (!_clientScopeValuesMatch(action.clientScopeId, expectedScope)) continue;
      }
      result.putIfAbsent(action.globalKey, () => <OfflineWatchProgressItem>[]).add(action);
    }
    return result;
  }

  Future<Map<String, OfflineWatchProgressItem>> getLatestWatchActionsForKeys(
    Set<String> globalKeys, {
    String? profileId,
    bool filterProfile = false,
    Map<String, String?>? clientScopeIdsByGlobalKey,
  }) async {
    final actionsByKey = await getWatchActionsForKeys(
      globalKeys,
      profileId: profileId,
      filterProfile: filterProfile,
      clientScopeIdsByGlobalKey: clientScopeIdsByGlobalKey,
    );
    return {for (final entry in actionsByKey.entries) entry.key: entry.value.first};
  }

  bool _clientScopeValuesMatch(String? actual, String? expected) {
    final normalizedActual = actual == null || actual.isEmpty ? null : actual;
    final normalizedExpected = expected == null || expected.isEmpty ? null : expected;
    return normalizedActual == normalizedExpected;
  }

  Future<({int rowId, int revision})> upsertProgressAction({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    required int viewOffset,
    required int? duration,
    required bool shouldMarkWatched,
  }) async {
    return _runPendingMutation(() async {
      final globalKey = buildGlobalKey(ServerId(serverId), ratingKey);
      final now = DateTime.now().millisecondsSinceEpoch;

      return transaction(() async {
        final existing =
            await (select(offlineWatchProgress)
                  ..where(
                    (t) =>
                        t.globalKey.equals(globalKey) &
                        _nullableTextPredicate(t.profileId, profileId) &
                        _nullableTextPredicate(t.clientScopeId, clientScopeId) &
                        t.actionType.equals(OfflineActionType.progress.id),
                  )
                  ..orderBy([(t) => OrderingTerm.asc(t.id)]))
                .get();

        final keep = existing.isEmpty ? null : existing.first;
        if (keep != null) {
          final nextRevision = keep.updatedAt + 1;
          final revision = now > nextRevision ? now : nextRevision;
          await (update(offlineWatchProgress)..where((t) => t.id.equals(keep.id))).write(
            OfflineWatchProgressCompanion(
              viewOffset: Value(viewOffset),
              duration: Value(duration),
              shouldMarkWatched: Value(shouldMarkWatched),
              profileId: Value(profileId),
              clientScopeId: Value(clientScopeId),
              updatedAt: Value(revision),
              syncAttempts: const Value(0),
              lastError: const Value<String?>(null),
            ),
          );
          final duplicateIds = existing.skip(1).map((row) => row.id).toList(growable: false);
          if (duplicateIds.isNotEmpty) {
            await (delete(offlineWatchProgress)..where((t) => t.id.isIn(duplicateIds))).go();
          }
          return (rowId: keep.id, revision: revision);
        }

        final rowId = await into(offlineWatchProgress).insert(
          OfflineWatchProgressCompanion.insert(
            serverId: serverId,
            profileId: Value(profileId),
            clientScopeId: Value(clientScopeId),
            ratingKey: ratingKey,
            globalKey: globalKey,
            actionType: OfflineActionType.progress.id,
            viewOffset: Value(viewOffset),
            duration: Value(duration),
            shouldMarkWatched: Value(shouldMarkWatched),
            createdAt: now,
            updatedAt: now,
          ),
        );
        return (rowId: rowId, revision: now);
      });
    });
  }

  Future<({int rowId, int revision})> insertWatchAction({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    required String actionType,
  }) async {
    return _runPendingMutation(() async {
      final globalKey = buildGlobalKey(ServerId(serverId), ratingKey);
      final now = DateTime.now().millisecondsSinceEpoch;

      return transaction(() async {
        await (delete(offlineWatchProgress)..where(
              (t) =>
                  t.globalKey.equals(globalKey) &
                  _nullableTextPredicate(t.profileId, profileId) &
                  _nullableTextPredicate(t.clientScopeId, clientScopeId),
            ))
            .go();

        final rowId = await into(offlineWatchProgress).insert(
          OfflineWatchProgressCompanion.insert(
            serverId: serverId,
            profileId: Value(profileId),
            clientScopeId: Value(clientScopeId),
            ratingKey: ratingKey,
            globalKey: globalKey,
            actionType: actionType,
            createdAt: now,
            updatedAt: now,
          ),
        );
        return (rowId: rowId, revision: now);
      });
    });
  }

  Future<int> deleteQueuedProgressForItem({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    int? beforeRevision,
  }) {
    return _runPendingMutation(() async {
      final globalKey = buildGlobalKey(ServerId(serverId), ratingKey);
      return (delete(offlineWatchProgress)..where(
            (t) =>
                t.globalKey.equals(globalKey) &
                _nullableTextPredicate(t.profileId, profileId) &
                _nullableTextPredicate(t.clientScopeId, clientScopeId) &
                t.actionType.equals(OfflineActionType.progress.id) &
                (beforeRevision == null ? const Constant(true) : t.updatedAt.isSmallerThanValue(beforeRevision)),
          ))
          .go();
    });
  }

  Future<bool> deleteWatchActionIfUnchanged(int id, int revision) {
    return _runPendingMutation(() async {
      final deleted = await (delete(
        offlineWatchProgress,
      )..where((t) => t.id.equals(id) & t.updatedAt.equals(revision))).go();
      return deleted != 0;
    });
  }

  Future<bool> updateSyncAttemptIfUnchanged(int id, int revision, String? errorMessage) {
    return _runPendingMutation(() async {
      final updated = await customUpdate(
        'UPDATE offline_watch_progress SET sync_attempts = sync_attempts + 1, last_error = ? '
        'WHERE id = ? AND updated_at = ?',
        variables: [Variable<String>(errorMessage), Variable<int>(id), Variable<int>(revision)],
        updates: {offlineWatchProgress},
      );
      return updated != 0;
    });
  }

  Future<int> getPendingSyncCount({String? profileId, int? maxSyncAttempts}) async {
    final query = selectOnly(offlineWatchProgress)..addColumns([offlineWatchProgress.id.count()]);
    if (profileId != null) {
      query.where(offlineWatchProgress.profileId.equals(profileId));
    }
    if (maxSyncAttempts != null) {
      query.where(offlineWatchProgress.syncAttempts.isSmallerThanValue(maxSyncAttempts));
    }
    final count = await query.map((row) => row.read(offlineWatchProgress.id.count())).getSingle();
    return count ?? 0;
  }

  Future<void> clearAllWatchActions() {
    return _runPendingMutation(() async {
      await delete(offlineWatchProgress).go();
    });
  }

  Future<void> deleteWatchActionsForProfile(String profileId) async {
    await _runPendingMutation(() async {
      await (delete(offlineWatchProgress)..where((t) => t.profileId.equals(profileId))).go();
    });
  }

  // ===========================================================================
  // Music session persistence (#2148)
  // ===========================================================================

  Future<void> upsertMusicSession(MusicSessionRow row) {
    return into(musicSessions).insertOnConflictUpdate(row);
  }

  Future<void> updateMusicSessionProgress({
    required String profileId,
    required int cursor,
    required int positionMs,
    required int updatedAt,
  }) async {
    await (update(musicSessions)..where((t) => t.profileId.equals(profileId))).write(
      MusicSessionsCompanion(cursor: Value(cursor), positionMs: Value(positionMs), updatedAt: Value(updatedAt)),
    );
  }

  Future<MusicSessionRow?> getMusicSession(String profileId) {
    return (select(musicSessions)..where((t) => t.profileId.equals(profileId))).getSingleOrNull();
  }

  Future<void> deleteMusicSessionForProfile(String profileId) async {
    await (delete(musicSessions)..where((t) => t.profileId.equals(profileId))).go();
  }
}

void configureUserSqlite(dynamic db) {
  db.execute('PRAGMA busy_timeout = 5000');
  // Switching a brand-new database from DELETE to WAL requires an exclusive
  // lock and can transiently return SQLITE_BUSY when two native openers race.
  for (var attempt = 0; attempt < 40; attempt++) {
    try {
      final rows = db.select('PRAGMA journal_mode') as List<dynamic>;
      final current = rows.isEmpty ? '' : '${rows.first['journal_mode']}'.toLowerCase();
      if (current == 'wal') break;
      db.execute('PRAGMA journal_mode = WAL');
      break;
    } on SqliteException catch (e) {
      if (e.resultCode != 5 || attempt == 39) rethrow;
      sleep(const Duration(milliseconds: 25));
    }
  }
  db.execute('PRAGMA synchronous = NORMAL');
  db.execute('PRAGMA foreign_keys = ON');
}

QueryExecutor _createUserNativeDatabase(File file) {
  return NativeDatabase.createInBackground(file, setup: configureUserSqlite);
}

Future<void> _removeOrphanedUserSidecars(File databaseFile) async {
  if (await databaseFile.exists()) return;
  final journal = File('${databaseFile.path}-journal');
  if (await journal.exists() && await journal.length() > 0) {
    throw StateError('用户数据库文件缺失且仍有回滚日志，请先从备份恢复完整资料。');
  }
  for (final suffix in const ['-wal', '-shm']) {
    final sidecar = File('${databaseFile.path}$suffix');
    try {
      if (await sidecar.exists()) await sidecar.delete();
    } on FileSystemException catch (error, stackTrace) {
      appLogger.w('Unable to remove orphaned user database sidecar ${sidecar.path}', error: error, stackTrace: stackTrace);
    }
  }
}
