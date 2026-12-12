import '../library/library_account_state.dart';
import '../library/media_document_schema.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../media/ids.dart';
import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'library_tables.dart';
import '../library/library_watch_state_store.dart';
import 'tables.dart';
import 'tvos_database_recovery_store.dart';
import '../models/download_models.dart';
import '../services/base_shared_preferences_service.dart';
import '../services/credential_vault.dart';
import '../utils/app_logger.dart';
import '../utils/serial_future_queue.dart';
import '../utils/global_key_utils.dart';
import '../utils/content_utils.dart';

part 'app_database.g.dart';
part 'app_database_storage.dart';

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

final class AppDatabaseBootstrap {
  const AppDatabaseBootstrap({required this.database, required this.recoveryOutcome});

  final AppDatabase database;
  final TvosDatabaseRecoveryOutcome recoveryOutcome;
}

@DriftDatabase(
  tables: [
    DownloadedMedia,
    DownloadOwners,
    DownloadQueue,
    ApiCache,
    OfflineWatchProgress,
    SyncRules,
    SyncRuleDownloads,
    DownloadCollections,
    DownloadCollectionSyncs,
    Connections,
    Profiles,
    ProfileConnections,
    MusicSessions,
    Mounts,
    LibraryItems,
    LibraryFiles,
    LibraryUserStates,
    WorkWatchStates,
    LibraryWorkBindings,
    LibraryGenres,
    LibraryItemGenres,
    LibraryPeople,
    LibraryCredits,
    LibraryLists,
    LibraryListItems,
    LibraryScanStates,
    LibrarySettings,
    SyncOutbox,
    SyncMetadata,
    DownloadedOnlineSubtitles,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._(QueryExecutor executor, {TvosDatabaseRecoveryStore? recoveryStore})
    : this._withRecovery(executor, recoveryStore);

  /// Test-only constructor — inject an in-memory [QueryExecutor]
  /// (e.g. `NativeDatabase.memory()`) so tests don't touch real disk.
  @visibleForTesting
  AppDatabase.forTesting(QueryExecutor executor, {TvosDatabaseRecoveryStore? recoveryStore})
    : this._withRecovery(executor, recoveryStore);
  AppDatabase._withRecovery(super.e, this._recoveryStore);

  final TvosDatabaseRecoveryStore? _recoveryStore;
  static final Object _durabilityZoneKey = Object();
  static final SerialFutureQueue _tvosRecoveryQueue = SerialFutureQueue();

  /// Resolves and opens the production database, removing orphaned WAL/SHM
  /// sidecars when the main database is absent (#1732), then eagerly completing
  /// Drift setup and migrations on non-tvOS. tvOS recovery retains ownership
  /// of database access ordering.
  static Future<AppDatabaseBootstrap> open({
    bool isTvos = const bool.fromEnvironment('TVOS_BUILD'),
    File? databaseFile,
    SharedPreferencesWithCache? preferences,
    QueryExecutor Function(File file)? executorFactory,
    TvosDatabaseRecoveryStore? recoveryStore,
    TvosDatabaseRecoveryPriorInstallEvidence? priorInstallEvidence,
  }) async {
    final openWatch = Stopwatch()..start();
    final file = databaseFile ?? await _resolveProductionDatabaseFile();
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }

    final databaseExisted = await file.exists();
    if (!databaseExisted) {
      if (await _scanFileFor(file).exists() && !await file.exists()) {
        throw StateError('缺少作品数据库，请恢复作品库备份。');
      }
      if (p.basename(file.path) == _libraryDatabaseName &&
          await File(p.join(file.parent.path, 'dsplay_downloads.db')).exists()) {
        throw StateError('此目录仍使用旧版单库。请先备份并离线转换为作品库和扫描库。');
      }
      await _removeOrphanedDatabaseSidecars(file);
      await _removeOrphanedDatabaseSidecars(_scanFileFor(file));
    }

    final prefs = preferences ?? await BaseSharedPreferencesService.sharedCache();
    final store = recoveryStore ?? TvosDatabaseRecoveryStore(prefs, isTvos: isTvos);
    final database = AppDatabase._((executorFactory ?? _createNativeDatabase)(file), recoveryStore: store);
    try {
      final select1Watch = Stopwatch()..start();
      if (!isTvos) {
        // Drift executors open lazily. Force the connection through setup and
        // migrations while failures are still covered by this close/rethrow
        // boundary and the caller's startup download-recovery decision.
        await database.customSelect('SELECT 1').get();
      }
      final select1Ms = select1Watch.elapsedMilliseconds;
      final reconcileWatch = Stopwatch()..start();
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
      final reconcileMs = reconcileWatch.elapsedMilliseconds;
      appLogger.d(
        'Startup timing (db.open): total=${openWatch.elapsedMilliseconds}ms '
        'select1=${select1Ms}ms reconcile=${reconcileMs}ms existed=$databaseExisted',
      );
      return AppDatabaseBootstrap(database: database, recoveryOutcome: outcome);
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  /// Wraps one complete registry identity mutation. Nested registry helpers
  /// share the outer commit and all identity/pending commits are serialized.
  Future<T> runIdentityMutation<T>(Future<T> Function() mutation) {
    return _runDurableMutation(TvosDatabaseRecoveryGroup.identity, mutation);
  }

  /// Establishes a fresh committed recovery generation only after a user has
  /// acknowledged [TvosDatabaseRecoveryOutcome.recoveryRequired] by starting
  /// a new sign-in. This keeps invalid evidence blocking automatic bootstrap
  /// while allowing the explicit recovery path to persist new identity rows.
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

  /// Recovery preferences are a second persisted copy of identity rows. Run
  /// the same credential-vault cutover before reading those rows so a legacy
  /// plaintext database can never become an authoritative plaintext image.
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
    // Drift's generated serializer is the recovery image's column schema:
    // `toJson`/`fromJson` use these camelCase keys, so the read and restore
    // sides can never drift apart when a column is added or renamed.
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

    // Recovery images from releases before the credential vault may contain
    // plaintext secrets. Protect them before they cross into Drift; already
    // protected values remain byte-identical because vault protection is
    // idempotent.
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
      // Recovery completion (the durable marker removal) is deliberately
      // separate from this transaction. Replace the snapshot-owned rows so a
      // restart can replay the same committed image after a crash or marker
      // removal failure without hitting primary-key conflicts.
      await delete(profileConnections).go();
      await delete(profiles).go();
      await delete(connections).go();
      await delete(offlineWatchProgress).go();
      // `toCompanion(false)` writes every column explicitly, including the
      // nulls, so a restored row is byte-identical to the captured one rather
      // than picking up column defaults.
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

  /// Columns that once existed in a snapshotted table and may still appear in
  /// committed recovery images written by older builds. They are stripped
  /// before the strict round-trip check in [_decodeRecoveryRow] so retiring a
  /// column does not brick restore on devices holding a pre-retirement image.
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

  /// Reads one row through drift's generated deserializer and rejects anything
  /// that does not round-trip back to the exact same map. Drift already throws
  /// on a missing or mistyped required column; the round-trip additionally
  /// rejects unknown and missing-but-nullable columns, which the serializer
  /// would otherwise accept silently.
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

  @override
  // v49 was used by the short-lived three-store layout.
  int get schemaVersion => 50;

  // SQLite enforces these three relationships with TEMP triggers across the
  // two files. Drift still needs the corresponding invalidations for watches.
  @override
  late final streamUpdateRules = StreamQueryUpdateRules([
    ...super.streamUpdateRules.rules,
    const WritePropagation(
      on: TableUpdateQuery.onTableName('mounts', limitUpdateKind: UpdateKind.delete),
      result: [
        TableUpdate('library_files', kind: UpdateKind.delete),
        TableUpdate('library_scan_states', kind: UpdateKind.delete),
      ],
    ),
    const WritePropagation(
      on: TableUpdateQuery.onTableName('library_catalog_entries', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('library_files', kind: UpdateKind.update)],
    ),
  ]);

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      // Enforce ProfileConnections → Profiles/Connections cascades.
      // Drift turns FKs *off* during migrations, so the per-connection
      // pragma we set in `_openConnection` is wiped on first open. This
      // hook runs after migrations and re-enables it for subsequent
      // queries — also applies to in-memory test databases that don't go
      // through `_openConnection`.
      beforeOpen: (details) async {
        final watch = Stopwatch()..start();
        if (!details.wasCreated && !details.hadUpgrade) await _openStores(createMigrator());
        await customStatement('PRAGMA foreign_keys = ON');
        await installScanRelations(this);
        final restoreWatch = Stopwatch()..start();
        final restoredItems = await LibraryWatchStateStore(this).restoreAll();
        appLogger.d(
          'Startup timing (db.beforeOpen): total=${watch.elapsedMilliseconds}ms '
          'restoreAll=${restoreWatch.elapsedMilliseconds}ms items=$restoredItems '
          'created=${details.wasCreated} upgraded=${details.hadUpgrade} '
          'v=${details.versionBefore}->${details.versionNow}',
        );
      },
      onCreate: _openStores,
      onUpgrade: (m, from, to) async {
        if (from != 48) throw StateError('此库为 v$from，客户端需要 v$to。请先备份并离线转换资料。');
        await _openStores(m);
      },
    );
  }

  Future<void> _ensureSyncJournalSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_journal (
        entity_type       TEXT NOT NULL,
        entity_key        TEXT NOT NULL,
        source_id         TEXT,
        relative_path     TEXT,
        work_key          TEXT,
        local_seq         INTEGER NOT NULL,
        payload_hash      TEXT NOT NULL,
        payload_json      TEXT NOT NULL,
        client_updated_at INTEGER NOT NULL,
        is_deleted        INTEGER NOT NULL DEFAULT 0,
        origin_device_id  TEXT,
        origin_epoch      TEXT,
        PRIMARY KEY (entity_type, entity_key)
      )
    ''');
    await customStatement('CREATE INDEX IF NOT EXISTS idx_sync_journal_seq ON sync_journal (local_seq)');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sync_journal_source_path ON sync_journal (source_id, relative_path)',
    );
    await customStatement('CREATE INDEX IF NOT EXISTS idx_sync_journal_work ON sync_journal (work_key)');
  }

  Future<void> _ensureWorkspaceArchiveSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_workspace_archives (
        workspace_key TEXT PRIMARY KEY,
        snapshot_json TEXT NOT NULL,
        updated_at    INTEGER NOT NULL
      )
    ''');
  }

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

  /// Claim pre-v18 offline watch actions for [profileId]. Those rows predate
  /// profile ownership and have `NULL profile_id`; the first active profile
  /// inherits them so already-watched offline progress is not stranded.
  Future<void> adoptLegacyOfflineWatchActionsForProfile(String profileId) async {
    if (profileId.isEmpty) return;
    await _runPendingMutation(
      () => (update(
        offlineWatchProgress,
      )..where((t) => t.profileId.isNull())).write(OfflineWatchProgressCompanion(profileId: Value(profileId))),
    );
  }

  /// Get pending watch actions for a specific server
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

  /// Get the latest action for a specific item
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

  /// Get the latest actions for multiple items in a single query
  ///
  /// Returns a map of globalKey -> latest action for each key.
  /// Keys with no actions will not be present in the returned map.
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

  /// Insert or update a progress action (merges with existing).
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
          // The row id survives a merge, so its timestamp must advance even
          // when multiple playback updates land in one clock millisecond.
          final nextRevision = keep.updatedAt + 1;
          final revision = now > nextRevision ? now : nextRevision;
          // A merge is a new logical action; retry history belongs only to
          // the revision whose server write failed.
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

  /// Insert a manual watch action (watched or unwatched).
  /// Removes conflicting actions for the same item.
  Future<({int rowId, int revision})> insertWatchAction({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    required String actionType, // 'watched' or 'unwatched'
  }) async {
    return _runPendingMutation(() async {
      final globalKey = buildGlobalKey(ServerId(serverId), ratingKey);
      final now = DateTime.now().millisecondsSinceEpoch;

      return transaction(() async {
        // Remove conflicting actions (opposite action type and progress).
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

  /// Drop queued `progress` rows for one item, leaving `watched`/`unwatched`
  /// rows alone. Returns how many were removed.
  ///
  /// The mirror of the purge [insertWatchAction] performs: a terminal watch
  /// state written straight to the server (the online path, which queues
  /// nothing) also supersedes any progress still waiting to replay. Without
  /// it, [getPendingWatchActions] hands back the older progress row — it
  /// orders by `createdAt` — and replaying it rewrites the resume position the
  /// mark just cleared, pinning the item to Continue Watching (#1812).
  ///
  /// When [beforeRevision] is present, the notifier is settling a persisted
  /// offline mark. Its listener is asynchronous, so only older revisions are
  /// stale; an equal or newer progress revision is a genuine concurrent rewatch.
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

  /// Delete a watch action only if it is still the snapshotted revision.
  Future<bool> deleteWatchActionIfUnchanged(int id, int revision) {
    return _runPendingMutation(() async {
      final deleted = await (delete(
        offlineWatchProgress,
      )..where((t) => t.id.equals(id) & t.updatedAt.equals(revision))).go();
      return deleted != 0;
    });
  }

  /// Update the retry state only if the action is still the snapshotted revision.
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

  /// Clear all pending watch actions (e.g., after logout)
  Future<void> clearAllWatchActions() {
    return _runPendingMutation(() async {
      await delete(offlineWatchProgress).go();
    });
  }

  /// Drop a removed profile's queued watch actions (profile teardown).
  Future<void> deleteWatchActionsForProfile(String profileId) async {
    await _runPendingMutation(() async {
      await (delete(offlineWatchProgress)..where((t) => t.profileId.equals(profileId))).go();
    });
  }

  // ===========================================================================
  // Music session persistence (#2148)
  // ===========================================================================

  /// Full snapshot write: replaces the profile's persisted music session.
  Future<void> upsertMusicSession(MusicSessionRow row) {
    return into(musicSessions).insertOnConflictUpdate(row);
  }

  /// Cheap write-through for playhead/cursor changes — leaves the (possibly
  /// large) queue JSON untouched. No-op when no snapshot row exists.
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

  /// Drop a profile's persisted music session (user session end or profile
  /// teardown).
  Future<void> deleteMusicSessionForProfile(String profileId) async {
    await (delete(musicSessions)..where((t) => t.profileId.equals(profileId))).go();
  }

  Future<List<SyncRuleItem>> getSyncRules({String? profileId}) {
    final query = select(syncRules);
    if (profileId != null) {
      query.where((t) => t.profileId.equals(profileId));
    }
    return query.get();
  }

  Future<SyncRuleItem?> getSyncRule(String globalKey) {
    return (select(syncRules)..where((t) => t.globalKey.equals(globalKey))).getSingleOrNull();
  }

  Future<void> associateSyncRuleDownload(SyncRuleItem rule, String downloadGlobalKey) {
    return into(syncRuleDownloads).insertOnConflictUpdate(
      SyncRuleDownloadsCompanion.insert(
        syncRuleId: rule.id,
        profileId: rule.profileId,
        downloadGlobalKey: downloadGlobalKey,
      ),
    );
  }

  Future<void> markSyncRuleDownloadLinksInitialized(String globalKey) {
    return (update(syncRules)..where((t) => t.globalKey.equals(globalKey))).write(
      const SyncRulesCompanion(downloadLinksInitialized: Value(true)),
    );
  }

  /// Returns uninitialized collection/playlist rules and every show/season
  /// rule whose local ancestry-derived links must be refreshed before cleanup.
  Future<List<SyncRuleItem>> getUninitializedSyncRulesForServer({
    required String profileId,
    required ServerId serverId,
  }) {
    return (select(syncRules)..where(
          (t) =>
              t.profileId.equals(profileId) &
              t.serverId.equals(serverId) &
              (t.downloadLinksInitialized.equals(false) |
                  t.targetType.isIn(const [ContentTypes.show, ContentTypes.season])),
        ))
        .get();
  }

  Future<List<SyncRuleDownloadItem>> getSyncRuleDownloadLinks(int syncRuleId) {
    return (select(syncRuleDownloads)..where((t) => t.syncRuleId.equals(syncRuleId))).get();
  }

  Future<List<String>> getOwnedDownloadKeysForAncestorRule({
    required String profileId,
    required ServerId serverId,
    required String ratingKey,
    required bool matchGrandparent,
  }) async {
    final query = select(
      downloadedMedia,
    ).join([innerJoin(downloadOwners, downloadOwners.globalKey.equalsExp(downloadedMedia.globalKey))]);
    final ancestorMatches = matchGrandparent
        ? downloadedMedia.grandparentRatingKey.equals(ratingKey) | downloadedMedia.parentRatingKey.equals(ratingKey)
        : downloadedMedia.parentRatingKey.equals(ratingKey);
    query.where(
      downloadOwners.profileId.equals(profileId) &
          downloadedMedia.serverId.equals(serverId) &
          downloadedMedia.status.isIn([
            DownloadStatus.queued.index,
            DownloadStatus.downloading.index,
            DownloadStatus.completed.index,
            DownloadStatus.paused.index,
          ]) &
          ancestorMatches,
    );
    final rows = await query.get();
    return rows.map((row) => row.readTable(downloadedMedia).globalKey).toList(growable: false);
  }

  Future<List<String>> getExclusiveSyncRuleDownloadKeys(SyncRuleItem rule) async {
    final links = await getSyncRuleDownloadLinks(rule.id);
    if (links.isEmpty) return const [];

    final keys = links.map((link) => link.downloadGlobalKey).toSet();
    final allLinks = await (select(
      syncRuleDownloads,
    )..where((t) => t.profileId.equals(rule.profileId) & t.downloadGlobalKey.isIn(keys))).get();
    final linkedRuleCounts = <String, int>{};
    for (final link in allLinks) {
      linkedRuleCounts.update(link.downloadGlobalKey, (count) => count + 1, ifAbsent: () => 1);
    }
    return [
      for (final key in keys)
        if (linkedRuleCounts[key] == 1) key,
    ];
  }

  Future<void> insertSyncRule({
    String profileId = '',
    required ServerId serverId,
    required String ratingKey,
    required String globalKey,
    required String targetType,
    required int episodeCount,
    int mediaIndex = 0,
    String downloadFilter = 'unwatched',
    bool includeSpecials = true,
  }) async {
    // [insertOnConflictUpdate] defaults the conflict target to the primary
    // key (`id`), which is auto-incremented — the conflict never triggers
    // and the row's UNIQUE [globalKey] constraint blows up instead. Drive
    // the upsert off the public [globalKey] so re-creating a rule for the same
    // shared target updates the existing row.
    await into(syncRules).insert(
      SyncRulesCompanion.insert(
        serverId: serverId,
        profileId: Value(profileId),
        ratingKey: ratingKey,
        globalKey: globalKey,
        targetType: targetType,
        episodeCount: episodeCount,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        mediaIndex: Value(mediaIndex),
        downloadFilter: Value(downloadFilter),
        includeSpecials: Value(includeSpecials),
      ),
      onConflict: DoUpdate(
        (_) => SyncRulesCompanion(
          serverId: Value(serverId),
          profileId: Value(profileId),
          ratingKey: Value(ratingKey),
          targetType: Value(targetType),
          episodeCount: Value(episodeCount),
          mediaIndex: Value(mediaIndex),
          downloadFilter: Value(downloadFilter),
          includeSpecials: Value(includeSpecials),
        ),
        target: [syncRules.globalKey],
      ),
    );
  }

  /// Claim pre-v16 public sync rules for [profileId]. Rules created before
  /// profile ownership have an empty profile id and a public global key.
  Future<void> adoptLegacySyncRulesForProfile(String profileId) async {
    if (profileId.isEmpty) return;
    final legacyRules = await (select(syncRules)..where((t) => t.profileId.equals(''))).get();
    for (final rule in legacyRules) {
      final scopedKey = buildProfileScopedGlobalKey(profileId, ServerId(rule.serverId), rule.ratingKey);
      final duplicate = await getSyncRule(scopedKey);
      if (duplicate != null) {
        await (delete(syncRules)..where((t) => t.id.equals(rule.id))).go();
        continue;
      }
      await (update(syncRules)..where((t) => t.id.equals(rule.id))).write(
        SyncRulesCompanion(profileId: Value(profileId), globalKey: Value(scopedKey)),
      );
      await (update(
        syncRuleDownloads,
      )..where((t) => t.syncRuleId.equals(rule.id))).write(SyncRuleDownloadsCompanion(profileId: Value(profileId)));
    }
  }

  Future<void> _writeSyncRule(String globalKey, SyncRulesCompanion values) async {
    await (update(syncRules)..where((t) => t.globalKey.equals(globalKey))).write(values);
  }

  Future<void> updateSyncRuleEnabled(String globalKey, bool enabled) =>
      _writeSyncRule(globalKey, SyncRulesCompanion(enabled: Value(enabled)));

  /// Patch one existing rule without replacing concurrent execution metadata.
  /// The id check rejects delete/recreate races for the same target.
  Future<SyncRuleItem> updateSyncRuleOptions(
    SyncRuleItem expected, {
    int? episodeCount,
    String? downloadFilter,
    bool? enabled,
    bool? includeSpecials,
    int? mediaIndex,
    required void Function() checkCurrent,
  }) => transaction(() async {
    checkCurrent();
    final current = await getSyncRule(expected.globalKey);
    checkCurrent();
    if (current == null || current.id != expected.id || current.profileId != expected.profileId) {
      throw StateError('Sync rule no longer exists');
    }
    await (update(syncRules)..where((t) => t.id.equals(expected.id) & t.profileId.equals(expected.profileId))).write(
      SyncRulesCompanion(
        episodeCount: episodeCount == null ? const Value.absent() : Value(episodeCount),
        downloadFilter: downloadFilter == null ? const Value.absent() : Value(downloadFilter),
        enabled: enabled == null ? const Value.absent() : Value(enabled),
        includeSpecials: includeSpecials == null ? const Value.absent() : Value(includeSpecials),
        mediaIndex: mediaIndex == null ? const Value.absent() : Value(mediaIndex),
      ),
    );
    checkCurrent();
    final updated = await getSyncRule(expected.globalKey);
    checkCurrent();
    if (updated == null) throw StateError('Sync rule no longer exists');
    return updated;
  });

  Future<void> completeSyncRuleExecution(String globalKey) {
    return (update(syncRules)..where((t) => t.globalKey.equals(globalKey))).write(
      SyncRulesCompanion(
        lastExecutedAt: Value(DateTime.now().millisecondsSinceEpoch),
        downloadLinksInitialized: const Value(true),
      ),
    );
  }

  Future<void> deleteSyncRule(String globalKey) async {
    await (delete(syncRules)..where((t) => t.globalKey.equals(globalKey))).go();
  }

  /// Drop a removed profile's sync rules (profile teardown).
  Future<void> deleteSyncRulesForProfile(String profileId) async {
    await (delete(syncRules)..where((t) => t.profileId.equals(profileId))).go();
  }

  /// Drop every sync rule (full logout).
  Future<void> clearAllSyncRules() async {
    await delete(syncRules).go();
  }

  /// Get all downloaded media items (for syncing watch states)
  Future<List<DownloadedMediaItem>> getAllDownloadedMetadata() {
    return (select(downloadedMedia)..where((t) => t.status.equals(DownloadStatus.completed.index))).get();
  }
}

/// The company/product pairs the app stored its profile under before each
/// rename. Windows derives the support directory from those strings.
///
/// `ttai.net/TTPlay` is the upstream fork's profile; `io.github.fu5502/DSPLAY`
/// is this app's profile before DSplay casing. Without the second entry the
/// rename would look like a fresh install and hide the user's library,
/// credentials and pending playback data.
const _legacyWindowsProfileFolders = [
  ['ttai.net', 'TTPlay'],
  ['io.github.fu5502', 'DSPLAY'],
];

Future<File> _resolveProductionDatabaseFile() async {
  final dbFolder = (Platform.isAndroid || Platform.isIOS)
      ? await getApplicationDocumentsDirectory()
      : await getApplicationSupportDirectory();
  if (Platform.isWindows) await _adoptLegacyWindowsProfile(dbFolder);
  return File(p.join(dbFolder.path, _libraryDatabaseName));
}

/// Copies the pre-rename profile into [target] once.
///
/// The rename moved `%APPDATA%\<company>\<product>`, so a fresh install would
/// otherwise start with an empty library while the old profile still sits on
/// disk. Copies everything — settings, credentials, artwork, downloads and the
/// databases — renaming the database files to their new names. An existing new
/// profile is never touched, and a failed copy is retried on the next launch.
Future<void> _adoptLegacyWindowsProfile(Directory target) async {
  if (await File(p.join(target.path, _libraryDatabaseName)).exists()) return;
  final appData = Platform.environment['APPDATA'];
  if (appData == null || appData.isEmpty) return;
  for (final segments in _legacyWindowsProfileFolders) {
    final legacy = Directory(p.joinAll([appData, ...segments]));
    if (!await File(p.join(legacy.path, 'ttplay_library.db')).exists() &&
        !await File(p.join(legacy.path, _libraryDatabaseName)).exists()) {
      continue;
    }
    try {
      await for (final entity in legacy.list(recursive: true, followLinks: false)) {
        final relative = p.relative(entity.path, from: legacy.path);
        final destination = p.join(target.path, relative);
        if (entity is Directory) {
          await Directory(destination).create(recursive: true);
        } else if (entity is File) {
          await Directory(p.dirname(destination)).create(recursive: true);
          await entity.copy(_renamedLegacyDatabase(destination));
        }
      }
      appLogger.i('Adopted the pre-rename profile at ${legacy.path}');
    } catch (error, stackTrace) {
      appLogger.w('Could not adopt the pre-rename profile', error: error, stackTrace: stackTrace);
    }
    break;
  }
}

/// `ttplay_library.db(-journal)` → `dsplay_library.db(-journal)`.
String _renamedLegacyDatabase(String path) {
  final name = p.basename(path);
  if (!name.startsWith('ttplay_')) return path;
  return p.join(p.dirname(path), 'dsplay_${name.substring('ttplay_'.length)}');
}

/// Best-effort removal for sidecars left without a main database after an
/// interrupted write. This runs on every platform but only when the caller has
/// confirmed the main database is absent (#1732).
Future<void> _removeOrphanedDatabaseSidecars(File databaseFile) async {
  if (await databaseFile.exists()) return;
  final journal = File('${databaseFile.path}-journal');
  if (await journal.exists() && await journal.length() > 0) {
    throw StateError('数据库文件缺失且仍有回滚日志，请先从备份恢复完整资料。');
  }
  for (final suffix in const ['-wal', '-shm']) {
    final sidecar = File('${databaseFile.path}$suffix');
    try {
      if (await sidecar.exists()) await sidecar.delete();
    } on FileSystemException catch (error, stackTrace) {
      appLogger.w('Unable to remove orphaned database sidecar ${sidecar.path}', error: error, stackTrace: stackTrace);
    }
  }
}

QueryExecutor _createNativeDatabase(File file) {
  // TEMP constraints and attached files belong to a single connection.
  return NativeDatabase.createInBackground(file, readPool: 0, setup: (db) => db.execute('PRAGMA busy_timeout = 10000'));
}
