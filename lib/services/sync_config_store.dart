import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../library/local_library_client.dart';
import '../library_cloud/member_sync_outbox.dart';
import '../models/sync_config_entry.dart';
import '../utils/app_logger.dart';

/// Unified local + cloud-synced key-value configuration store backed by
/// [UserDatabase.userKvEntries], natively partitioned by account scope and
/// committed atomically alongside [UserDatabase.userSyncOutbox].
class SyncConfigStore {
  SyncConfigStore(this.db, {this.cloudBridge});

  final AppDatabase db;
  UserDatabase get _userDb => db.userDb;
  LocalCloudUserDataBridge? cloudBridge;

  final StreamController<SyncConfigChange> _changes = StreamController<SyncConfigChange>.broadcast();
  bool _disposed = false;

  Stream<SyncConfigChange> get changes => _changes.stream;

  static String storageKey(SyncConfigScope scope, String namespace, String itemKey) =>
      'kv:${scope.wireName}:$namespace:$itemKey';

  static String namespacePrefix(SyncConfigScope scope, String namespace) => 'kv:${scope.wireName}:$namespace:';

  Future<Map<String, dynamic>?> readRaw(SyncConfigScope scope, String namespace, String itemKey) async {
    final activeScope = await _userDb.activeScope();
    final row =
        await (_userDb.select(_userDb.userKvEntries)..where(
              (t) =>
                  t.scope.equals(activeScope) &
                  t.syncScope.equals(scope.wireName) &
                  t.namespace.equals(namespace) &
                  t.itemKey.equals(itemKey),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    try {
      final decoded = jsonDecode(row.valueJson);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<T?> read<T>(SyncConfigSpec<T> spec, String itemKey) async {
    final raw = await readRaw(spec.scope, spec.namespace, itemKey);
    if (raw == null) return null;
    try {
      final parsed = spec.decode(raw);
      return spec.validate(parsed) ? parsed : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Map<String, dynamic>>> listRawByNamespace(SyncConfigScope scope, String namespace) async {
    final activeScope = await _userDb.activeScope();
    final rows =
        await (_userDb.select(_userDb.userKvEntries)..where(
              (t) =>
                  t.scope.equals(activeScope) &
                  t.syncScope.equals(scope.wireName) &
                  t.namespace.equals(namespace),
            ))
            .get();
    final out = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      if (row.itemKey.isEmpty) continue;
      try {
        final decoded = jsonDecode(row.valueJson);
        if (decoded is Map) {
          out[row.itemKey] = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return out;
  }

  Future<void> _stage(
    String activeScope,
    SyncConfigScope scope,
    String key,
    String namespace,
    Map<String, dynamic> data,
  ) async {
    await MemberSyncOutbox.putInUserDb(
      _userDb,
      'kv',
      storageKey(scope, namespace, key),
      {'scope': scope.wireName, 'namespace': namespace, 'key': key, ...data},
      scope: activeScope,
    );
  }

  Future<void> writeRaw({
    required SyncConfigScope scope,
    required String namespace,
    required String itemKey,
    required Map<String, dynamic> value,
    String? workKey,
    bool syncToCloud = true,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cleanWorkKey = workKey?.trim();
    final normalizedWorkKey = (cleanWorkKey != null && cleanWorkKey.isNotEmpty) ? cleanWorkKey : null;
    await _userDb.transaction(() async {
      final activeScope = await _userDb.activeScope();
      await _userDb
          .into(_userDb.userKvEntries)
          .insertOnConflictUpdate(
            UserKvEntriesCompanion.insert(
              scope: Value(activeScope),
              syncScope: scope.wireName,
              namespace: namespace,
              itemKey: itemKey,
              workKey: Value(normalizedWorkKey),
              valueJson: jsonEncode(value),
              updatedAt: nowMs,
            ),
          );
      if (syncToCloud) {
        await _stage(activeScope, scope, itemKey, namespace, {'value': value, 'work_key': ?normalizedWorkKey});
      }
    });
    _emit(
      SyncConfigChange(
        scope: scope,
        namespace: namespace,
        itemKey: itemKey,
        workKey: normalizedWorkKey,
        value: Map<String, dynamic>.from(value),
        deleted: false,
        updatedAt: nowMs,
        fromRemote: false,
      ),
    );

    final bridge = cloudBridge;
    if (syncToCloud && bridge != null) {
      try {
        if (bridge.usesDurableOutbox) {
          await bridge.flushOutbox();
          return;
        }
        await bridge
            .putCloudKv(
              scope: scope.wireName,
              namespace: namespace,
              key: itemKey,
              value: value,
              workKey: normalizedWorkKey,
            )
            .timeout(const Duration(seconds: 6));
      } catch (e) {
        appLogger.d('Cloud KV sync skipped for ${scope.wireName}/$namespace/$itemKey: $e');
      }
    }
  }

  Future<void> write<T>(SyncConfigSpec<T> spec, String itemKey, T value, {String? workKey, bool syncToCloud = true}) {
    if (!spec.validate(value)) {
      throw ArgumentError('Invalid sync config value for ${spec.namespace}/$itemKey');
    }
    return writeRaw(
      scope: spec.scope,
      namespace: spec.namespace,
      itemKey: itemKey,
      value: spec.encode(value),
      workKey: workKey,
      syncToCloud: syncToCloud,
    );
  }

  Future<void> delete({
    required SyncConfigScope scope,
    required String namespace,
    required String itemKey,
    bool syncToCloud = true,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await _userDb.transaction(() async {
      final activeScope = await _userDb.activeScope();
      await (_userDb.delete(_userDb.userKvEntries)..where(
            (t) =>
                t.scope.equals(activeScope) &
                t.syncScope.equals(scope.wireName) &
                t.namespace.equals(namespace) &
                t.itemKey.equals(itemKey),
          ))
          .go();
      if (syncToCloud) await _stage(activeScope, scope, itemKey, namespace, {'remove': true});
    });
    _emit(
      SyncConfigChange(
        scope: scope,
        namespace: namespace,
        itemKey: itemKey,
        deleted: true,
        updatedAt: nowMs,
        fromRemote: false,
      ),
    );

    final bridge = cloudBridge;
    if (syncToCloud && bridge != null) {
      try {
        if (bridge.usesDurableOutbox) {
          await bridge.flushOutbox();
          return;
        }
        await bridge
            .deleteCloudKv(scope: scope.wireName, namespace: namespace, key: itemKey)
            .timeout(const Duration(seconds: 6));
      } catch (e) {
        appLogger.d('Cloud KV delete skipped for ${scope.wireName}/$namespace/$itemKey: $e');
      }
    }
  }

  Future<bool> applyRemoteEntry(Map<String, dynamic> raw) async {
    final scope = SyncConfigScope.fromWireName(raw['scope'] as String?);
    final namespace = (raw['namespace'] as String? ?? '').trim();
    final itemKey = (raw['item_key'] as String? ?? '').trim();
    if (scope == null || namespace.isEmpty || itemKey.isEmpty) return false;

    if (raw['deleted'] == true) {
      return applyRemoteDelete(scope: scope, namespace: namespace, itemKey: itemKey);
    }

    final rawVal = raw['value'];
    if (rawVal is! Map) return false;
    final valueMap = Map<String, dynamic>.from(rawVal);
    final updatedAt = (raw['updated_at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    final rawWorkKey = (raw['work_key'] as String?)?.trim();
    final workKey = (rawWorkKey != null && rawWorkKey.isNotEmpty) ? rawWorkKey : null;

    final outboxKey = storageKey(scope, namespace, itemKey);
    final applied = await _userDb.transaction(() async {
      final activeScope = await _userDb.activeScope();
      if (await MemberSyncOutbox.hasPendingInUserDb(_userDb, 'kv', outboxKey, scope: activeScope)) {
        return false;
      }
      await _userDb
          .into(_userDb.userKvEntries)
          .insertOnConflictUpdate(
            UserKvEntriesCompanion.insert(
              scope: Value(activeScope),
              syncScope: scope.wireName,
              namespace: namespace,
              itemKey: itemKey,
              workKey: Value(workKey),
              valueJson: jsonEncode(valueMap),
              updatedAt: updatedAt,
            ),
          );
      return true;
    });
    if (!applied) return false;
    _emit(
      SyncConfigChange(
        scope: scope,
        namespace: namespace,
        itemKey: itemKey,
        workKey: workKey,
        value: valueMap,
        deleted: false,
        updatedAt: updatedAt,
        fromRemote: true,
      ),
    );
    return true;
  }

  Future<bool> applyRemoteDelete({
    required SyncConfigScope scope,
    required String namespace,
    required String itemKey,
  }) async {
    final outboxKey = storageKey(scope, namespace, itemKey);
    final deletedCount = await _userDb.transaction(() async {
      final activeScope = await _userDb.activeScope();
      if (await MemberSyncOutbox.hasPendingInUserDb(_userDb, 'kv', outboxKey, scope: activeScope)) {
        return null;
      }
      return (_userDb.delete(_userDb.userKvEntries)..where(
            (t) =>
                t.scope.equals(activeScope) &
                t.syncScope.equals(scope.wireName) &
                t.namespace.equals(namespace) &
                t.itemKey.equals(itemKey),
          ))
          .go();
    });
    if (deletedCount == null) return false;
    _emit(
      SyncConfigChange(
        scope: scope,
        namespace: namespace,
        itemKey: itemKey,
        deleted: true,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        fromRemote: true,
      ),
    );
    return deletedCount > 0;
  }

  /// Removes all KV entries for the active scope (used only by explicit tests/resets).
  Future<int> clearAllLocalKv() async {
    final activeScope = await _userDb.activeScope();
    return (_userDb.delete(_userDb.userKvEntries)..where((t) => t.scope.equals(activeScope))).go();
  }

  void _emit(SyncConfigChange change) {
    if (!_disposed && !_changes.isClosed) {
      _changes.add(change);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_changes.close());
  }
}
