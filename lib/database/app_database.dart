import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../library/library_account_state.dart';
import '../library/library_watch_state_store.dart';
import '../library/media_document_schema.dart';
import '../media/ids.dart';
import '../models/download_models.dart';
import '../services/base_shared_preferences_service.dart';
import '../utils/app_logger.dart';
import '../utils/content_utils.dart';
import '../utils/global_key_utils.dart';
import 'library_tables.dart';
import 'tables.dart';
import 'tvos_database_recovery_store.dart';
import 'user_database.dart';

export 'user_database.dart';

part 'app_database.g.dart';
part 'app_database_storage.dart';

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
    SyncRules,
    SyncRuleDownloads,
    DownloadCollections,
    DownloadCollectionSyncs,
    Mounts,
    LibraryItems,
    LibraryFiles,
    LibraryUserStates,
    LibraryWorkBindings,
    LibraryGenres,
    LibraryItemGenres,
    LibraryPeople,
    LibraryCredits,
    LibraryLists,
    LibraryListItems,
    LibraryScanStates,
    LibrarySettings,
    DownloadedOnlineSubtitles,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._(super.e, this._ownsUserDb, {required this.userDb});

  /// Test-only constructor — injects an in-memory [QueryExecutor] paired with
  /// an independent in-memory [UserDatabase] unless one is provided.
  @visibleForTesting
  AppDatabase.forTesting(
    QueryExecutor executor, {
    UserDatabase? userDb,
    TvosDatabaseRecoveryStore? recoveryStore,
  }) : this._(
         executor,
         userDb == null,
         // ignore: invalid_use_of_visible_for_testing_member
         userDb: userDb ?? UserDatabase.forTesting(NativeDatabase.memory(), recoveryStore: recoveryStore),
       );

  /// Test-only constructor for disk-backed tests so `library.db` + `scan.db`
  /// and the companion `*.user.db` survive close/reopen cycles independently.
  @visibleForTesting
  factory AppDatabase.forTestingFile(
    File file, {
    UserDatabase? userDb,
    TvosDatabaseRecoveryStore? recoveryStore,
  }) {
    final ownedUserDb = userDb == null;
    final resolvedUserDb =
        userDb ??
        // ignore: invalid_use_of_visible_for_testing_member
        UserDatabase.forTesting(
          NativeDatabase(userDatabaseFileFor(file), setup: configureUserSqlite),
          recoveryStore: recoveryStore,
        );
    return AppDatabase._(NativeDatabase(file), ownedUserDb, userDb: resolvedUserDb);
  }

  /// Independent WAL database owning durable user state (watch history, user
  /// lists, KV preferences, personal sync outbox, profiles, connections,
  /// offline watch actions, music sessions, and session metadata).
  final UserDatabase userDb;
  final bool _ownsUserDb;

  @override
  Future<void> close() async {
    Object? firstError;
    StackTrace? firstStack;
    try {
      await super.close();
    } catch (error, stackTrace) {
      firstError = error;
      firstStack = stackTrace;
    }
    if (_ownsUserDb) {
      try {
        await userDb.close();
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStack ??= stackTrace;
      }
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
  }

  /// Resolves and opens the independent [UserDatabase] (`ttplay_user.db`) and
  /// the paired catalog/scan databases (`ttplay_library.db` + `ttplay_scan.db`).
  ///
  /// Deleting `ttplay_library.db` + `ttplay_scan.db` while keeping
  /// `ttplay_user.db` is valid and automatically recreates the catalog pair and
  /// mirrors the active scope / projections from `ttplay_user.db`.
  static Future<AppDatabaseBootstrap> open({
    bool isTvos = const bool.fromEnvironment('TVOS_BUILD'),
    File? databaseFile,
    SharedPreferencesWithCache? preferences,
    QueryExecutor Function(File file)? executorFactory,
    QueryExecutor Function(File file)? userExecutorFactory,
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
        throw StateError('缺少作品数据库，请从同一次备份恢复作品库和扫描库。');
      }
      if (p.basename(file.path) == _libraryDatabaseName &&
          await File(p.join(file.parent.path, 'ttplay_downloads.db')).exists()) {
        throw StateError('此目录仍使用旧版单库。请先备份并离线转换为作品库和扫描库。');
      }
      await _removeOrphanedDatabaseSidecars(file);
      await _removeOrphanedDatabaseSidecars(_scanFileFor(file));
    }

    final prefs = preferences ?? await BaseSharedPreferencesService.sharedCache();
    final userFile = userDatabaseFileFor(file);
    final userBootstrap = await UserDatabase.open(
      databaseFile: userFile,
      isTvos: isTvos,
      preferences: prefs,
      executorFactory: userExecutorFactory,
      recoveryStore: recoveryStore,
      priorInstallEvidence: priorInstallEvidence,
    );

    final database = AppDatabase._(
      (executorFactory ?? _createNativeDatabase)(file),
      true,
      userDb: userBootstrap.database,
    );
    try {
      final select1Watch = Stopwatch()..start();
      if (!isTvos) {
        // Drift executors open lazily. Force the connection through setup and
        // migrations while failures are still covered by this close/rethrow
        // boundary and the caller's startup download-recovery decision.
        await database.customSelect('SELECT 1').get();
      }
      final select1Ms = select1Watch.elapsedMilliseconds;
      appLogger.d(
        'Startup timing (db.open): total=${openWatch.elapsedMilliseconds}ms '
        'select1=${select1Ms}ms existed=$databaseExisted',
      );
      return AppDatabaseBootstrap(database: database, recoveryOutcome: userBootstrap.recoveryOutcome);
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  @override
  int get schemaVersion => 49;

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
      beforeOpen: (details) async {
        final watch = Stopwatch()..start();
        if (!details.wasCreated) {
          await _attachScanStore(create: false);
          await _verifyStorePair();
        }
        await customStatement('PRAGMA foreign_keys = ON');
        await installScanRelations(this);
        await syncActiveScopeMirrorFromUserDb();
        final restoreWatch = Stopwatch()..start();
        final restoredItems = await LibraryWatchStateStore(this).reconcileProjection(force: true);
        appLogger.d(
          'Startup timing (db.beforeOpen): total=${watch.elapsedMilliseconds}ms '
          'reconcile=${restoreWatch.elapsedMilliseconds}ms items=$restoredItems '
          'created=${details.wasCreated} upgraded=${details.hadUpgrade} '
          'v=${details.versionBefore}->${details.versionNow}',
        );
      },
      onCreate: (Migrator m) async {
        await _createStores(m);
      },
      onUpgrade: (_, from, to) async => throw StateError('此库为 v$from，客户端需要 v$to。请先备份并离线转换资料。'),
    );
  }

  Future<void> _ensureProjectionStateSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS user_projection_state (
        singleton INTEGER PRIMARY KEY CHECK(singleton=1),
        scope     TEXT NOT NULL,
        rev       INTEGER NOT NULL
      )
    ''');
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

  /// Reads the catalog DB's cached `(scope, rev)` projection watermark.
  Future<({String scope, int rev})?> readProjectionWatermark() async {
    final row = await customSelect(
      'SELECT scope, rev FROM user_projection_state WHERE singleton = 1',
    ).getSingleOrNull();
    if (row == null) return null;
    return (scope: row.read<String>('scope'), rev: row.read<int>('rev'));
  }

  /// Writes the catalog DB's cached `(scope, rev)` projection watermark.
  Future<void> writeProjectionWatermark(String scope, int rev) async {
    await customStatement(
      'INSERT OR REPLACE INTO user_projection_state(singleton, scope, rev) VALUES(1, ?, ?)',
      [scope, rev],
    );
  }

  /// Advances the catalog DB's watermark only if it is already caught up to
  /// `rev - 1` for [scope], so an earlier missed projection is never masked.
  Future<void> advanceProjectionWatermarkIfCaughtUp(String scope, int rev) async {
    final current = await readProjectionWatermark();
    if (current != null && current.scope == scope && current.rev == rev - 1) {
      await writeProjectionWatermark(scope, rev);
    }
  }

  /// Mirrors [UserDatabase.activeMemberScope] into `main.member_sync_active` so
  /// library-side SQL triggers and `LibraryDocumentCatalog` views see the active
  /// account scope without cross-database SQLite joins.
  Future<void> syncActiveScopeMirrorFromUserDb() async {
    final member = await userDb.activeMemberScope();
    if (member == null) {
      await customStatement('DELETE FROM member_sync_active');
    } else {
      await customStatement('INSERT OR REPLACE INTO member_sync_active VALUES(1, ?)', [member]);
    }
  }

  /// Sets the active account scope in [UserDatabase], mirrors it into
  /// `member_sync_active`, and reconciles catalog user projections.
  Future<void> setActiveScope(String scope) async {
    await userDb.setActiveScope(scope);
    await syncActiveScopeMirrorFromUserDb();
    await LibraryWatchStateStore(this).reconcileProjection(force: true);
  }

  // ===========================================================================
  // Delegated UserDatabase APIs (identity, offline watch queue, music sessions)
  // ===========================================================================

  Future<T> runIdentityMutation<T>(Future<T> Function() mutation) => userDb.runIdentityMutation(mutation);

  Future<void> acknowledgeTvosDatabaseRecoveryRequired() => userDb.acknowledgeTvosDatabaseRecoveryRequired();

  Future<List<OfflineWatchProgressItem>> getPendingWatchActions({String? profileId}) =>
      userDb.getPendingWatchActions(profileId: profileId);

  Future<void> adoptLegacyOfflineWatchActionsForProfile(String profileId) =>
      userDb.adoptLegacyOfflineWatchActionsForProfile(profileId);

  @visibleForTesting
  Future<List<OfflineWatchProgressItem>> getPendingWatchActionsForServer(ServerId serverId, {String? profileId}) =>
      // ignore: invalid_use_of_visible_for_testing_member
      userDb.getPendingWatchActionsForServer(serverId, profileId: profileId);

  @visibleForTesting
  Future<OfflineWatchProgressItem?> getLatestWatchAction(
    String globalKey, {
    String? profileId,
    bool filterProfile = false,
    String? clientScopeId,
    bool filterClientScope = false,
  }) =>
      // ignore: invalid_use_of_visible_for_testing_member
      userDb.getLatestWatchAction(
        globalKey,
        profileId: profileId,
        filterProfile: filterProfile,
        clientScopeId: clientScopeId,
        filterClientScope: filterClientScope,
      );

  Future<List<OfflineWatchProgressItem>> getWatchActionsForKey(
    String globalKey, {
    String? profileId,
    bool filterProfile = false,
    String? clientScopeId,
    bool filterClientScope = false,
  }) => userDb.getWatchActionsForKey(
    globalKey,
    profileId: profileId,
    filterProfile: filterProfile,
    clientScopeId: clientScopeId,
    filterClientScope: filterClientScope,
  );

  Future<Map<String, List<OfflineWatchProgressItem>>> getWatchActionsForKeys(
    Set<String> globalKeys, {
    String? profileId,
    bool filterProfile = false,
    Map<String, String?>? clientScopeIdsByGlobalKey,
  }) => userDb.getWatchActionsForKeys(
    globalKeys,
    profileId: profileId,
    filterProfile: filterProfile,
    clientScopeIdsByGlobalKey: clientScopeIdsByGlobalKey,
  );

  Future<Map<String, OfflineWatchProgressItem>> getLatestWatchActionsForKeys(
    Set<String> globalKeys, {
    String? profileId,
    bool filterProfile = false,
    Map<String, String?>? clientScopeIdsByGlobalKey,
  }) => userDb.getLatestWatchActionsForKeys(
    globalKeys,
    profileId: profileId,
    filterProfile: filterProfile,
    clientScopeIdsByGlobalKey: clientScopeIdsByGlobalKey,
  );

  Future<({int rowId, int revision})> upsertProgressAction({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    required int viewOffset,
    required int? duration,
    required bool shouldMarkWatched,
  }) => userDb.upsertProgressAction(
    profileId: profileId,
    serverId: serverId,
    clientScopeId: clientScopeId,
    ratingKey: ratingKey,
    viewOffset: viewOffset,
    duration: duration,
    shouldMarkWatched: shouldMarkWatched,
  );

  Future<({int rowId, int revision})> insertWatchAction({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    required String actionType,
  }) => userDb.insertWatchAction(
    profileId: profileId,
    serverId: serverId,
    clientScopeId: clientScopeId,
    ratingKey: ratingKey,
    actionType: actionType,
  );

  Future<int> deleteQueuedProgressForItem({
    String? profileId,
    required ServerId serverId,
    String? clientScopeId,
    required String ratingKey,
    int? beforeRevision,
  }) => userDb.deleteQueuedProgressForItem(
    profileId: profileId,
    serverId: serverId,
    clientScopeId: clientScopeId,
    ratingKey: ratingKey,
    beforeRevision: beforeRevision,
  );

  Future<bool> deleteWatchActionIfUnchanged(int id, int revision) => userDb.deleteWatchActionIfUnchanged(id, revision);

  Future<bool> updateSyncAttemptIfUnchanged(int id, int revision, String? errorMessage) =>
      userDb.updateSyncAttemptIfUnchanged(id, revision, errorMessage);

  Future<int> getPendingSyncCount({String? profileId, int? maxSyncAttempts}) =>
      userDb.getPendingSyncCount(profileId: profileId, maxSyncAttempts: maxSyncAttempts);

  Future<void> clearAllWatchActions() => userDb.clearAllWatchActions();

  Future<void> deleteWatchActionsForProfile(String profileId) => userDb.deleteWatchActionsForProfile(profileId);

  Future<void> upsertMusicSession(MusicSessionRow row) => userDb.upsertMusicSession(row);

  Future<void> updateMusicSessionProgress({
    required String profileId,
    required int cursor,
    required int positionMs,
    required int updatedAt,
  }) => userDb.updateMusicSessionProgress(
    profileId: profileId,
    cursor: cursor,
    positionMs: positionMs,
    updatedAt: updatedAt,
  );

  Future<MusicSessionRow?> getMusicSession(String profileId) => userDb.getMusicSession(profileId);

  Future<void> deleteMusicSessionForProfile(String profileId) => userDb.deleteMusicSessionForProfile(profileId);

  // ===========================================================================
  // Download sync rules & downloaded media (remain in AppDatabase)
  // ===========================================================================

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

  Future<void> deleteSyncRulesForProfile(String profileId) async {
    await (delete(syncRules)..where((t) => t.profileId.equals(profileId))).go();
  }

  Future<void> clearAllSyncRules() async {
    await delete(syncRules).go();
  }

  Future<List<DownloadedMediaItem>> getAllDownloadedMetadata() {
    return (select(downloadedMedia)..where((t) => t.status.equals(DownloadStatus.completed.index))).get();
  }
}

Future<File> _resolveProductionDatabaseFile() async {
  final dbFolder = (Platform.isAndroid || Platform.isIOS)
      ? await getApplicationDocumentsDirectory()
      : await getApplicationSupportDirectory();
  return File(p.join(dbFolder.path, _libraryDatabaseName));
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
  return NativeDatabase.createInBackground(file, readPool: 0, setup: (db) => db.execute('PRAGMA busy_timeout = 5000'));
}
