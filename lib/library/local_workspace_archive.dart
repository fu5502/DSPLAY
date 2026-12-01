import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'library_watch_state_store.dart';

/// Snapshots and restores the offline local library workspace inside
/// `sync_workspace_archives` without touching device identity or paired LAN
/// keys in `sync_metadata`.
class LocalWorkspaceArchive {
  LocalWorkspaceArchive(this.db);

  final AppDatabase db;
  UserDatabase get _userDb => db.userDb;

  static const String localWorkspaceKey = 'local';
  static const String _gzPrefix = 'gz:';
  static const String _bytesMarker = '__plezy_b64';

  /// Ordered parent-before-child so a clean replay respects foreign keys.
  static const List<String> _captureLibraryTables = [
    'mounts',
    'library_settings',
    'library_scan_states',
    'library_season_details',
    'library_catalog_entries',
    'library_files',
    'library_user_states',
    'library_work_bindings',
    'library_genres',
    'library_item_genres',
    'library_people',
    'library_credits',
    'library_lists',
    'library_list_items',
  ];

  static const List<String> _captureUserTables = [
    'user_watch_states',
    'user_lists',
    'user_list_entries',
    'user_kv_entries',
  ];

  /// Reverse child-before-parent order for clean deletion.
  static const List<String> _deleteLibraryOrder = [
    'library_list_items',
    'library_lists',
    'library_credits',
    'library_people',
    'library_item_genres',
    'library_genres',
    'library_work_bindings',
    'library_user_states',
    'library_files',
    'library_catalog_entries',
    'library_season_details',
    'library_scan_states',
    'library_settings',
    'mounts',
    'user_projection_state',
  ];

  static const List<String> _deleteUserOrder = [
    'user_list_entries',
    'user_lists',
    'user_watch_states',
    'user_kv_entries',
  ];

  Future<bool> hasArchive([String workspaceKey = localWorkspaceKey]) async {
    final row = await db
        .customSelect(
          'SELECT 1 AS hit FROM sync_workspace_archives WHERE workspace_key = ? LIMIT 1',
          variables: [Variable.withString(workspaceKey)],
        )
        .getSingleOrNull();
    return row != null;
  }

  Future<bool> hasLocalLibraryData() async {
    for (final table in const ['mounts', 'library_catalog_entries', 'library_lists']) {
      final row = await db.customSelect('SELECT 1 AS hit FROM $table LIMIT 1').getSingleOrNull();
      if (row != null) return true;
    }
    for (final table in const ['user_watch_states', 'user_lists']) {
      final row = await _userDb.customSelect('SELECT 1 AS hit FROM $table LIMIT 1').getSingleOrNull();
      if (row != null) return true;
    }
    return false;
  }

  Future<void> captureSnapshot([String workspaceKey = localWorkspaceKey]) async {
    final userTables = <String, List<Map<String, dynamic>>>{};
    await _userDb.transaction(() async {
      for (final table in _captureUserTables) {
        final rows = await _userDb.customSelect('SELECT * FROM $table').get();
        userTables[table] = [
          for (final row in rows) {for (final entry in row.data.entries) entry.key: _encodeValue(entry.value)},
        ];
      }
    });

    await db.transaction(() async {
      final tables = <String, List<Map<String, dynamic>>>{...userTables};
      for (final table in _captureLibraryTables) {
        final rows = await db.customSelect('SELECT * FROM $table').get();
        tables[table] = [
          for (final row in rows) {for (final entry in row.data.entries) entry.key: _encodeValue(entry.value)},
        ];
      }

      final jsonStr = jsonEncode({'version': 2, 'captured_at': clock.now().millisecondsSinceEpoch, 'tables': tables});
      final compressed = gzip.encode(utf8.encode(jsonStr));
      final encoded = '$_gzPrefix${base64Encode(compressed)}';

      await db.customInsert(
        'INSERT OR REPLACE INTO sync_workspace_archives (workspace_key, snapshot_json, updated_at) VALUES (?, ?, ?)',
        variables: [
          Variable.withString(workspaceKey),
          Variable.withString(encoded),
          Variable.withInt(clock.now().millisecondsSinceEpoch),
        ],
      );
    });
  }

  Future<bool> restoreSnapshot([String workspaceKey = localWorkspaceKey, bool deleteArchiveAfterRestore = true]) async {
    final archRow = await db
        .customSelect(
          'SELECT snapshot_json FROM sync_workspace_archives WHERE workspace_key = ?',
          variables: [Variable.withString(workspaceKey)],
        )
        .getSingleOrNull();
    if (archRow == null) return false;

    final rawSnap = archRow.read<String>('snapshot_json');
    final decodedStr = rawSnap.startsWith(_gzPrefix)
        ? utf8.decode(gzip.decode(base64Decode(rawSnap.substring(_gzPrefix.length))))
        : rawSnap;
    final payload = jsonDecode(decodedStr);
    if (payload is! Map) return false;
    final tablesRaw = payload['tables'];
    if (tablesRaw is! Map) return false;

    await _userDb.transaction(() async {
      await _userDb.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in _deleteUserOrder) {
        await _userDb.customStatement('DELETE FROM $table');
      }
      for (final table in _captureUserTables) {
        final rawList = tablesRaw[table];
        if (rawList is! List || rawList.isEmpty) continue;
        final validColumns = await _tableColumnsOn(_userDb, table);
        if (validColumns.isEmpty) continue;
        for (final rawRow in rawList) {
          if (rawRow is! Map) continue;
          final cols = <String>[];
          final vars = <Variable<Object>>[];
          for (final entry in rawRow.entries) {
            final col = entry.key.toString();
            if (!validColumns.contains(col)) continue;
            cols.add(col);
            vars.add(_toVariable(_decodeValue(entry.value)));
          }
          if (cols.isEmpty) continue;
          final placeholders = List<String>.filled(cols.length, '?').join(', ');
          await _userDb.customInsert(
            'INSERT OR REPLACE INTO $table (${cols.join(', ')}) VALUES ($placeholders)',
            variables: vars,
          );
        }
      }
      await _userDb.bumpProjectionRev();
    });

    await db.transaction(() async {
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in _deleteLibraryOrder) {
        await db.customStatement('DELETE FROM $table');
      }

      for (final table in _captureLibraryTables) {
        final rawList = tablesRaw[table];
        if (rawList is! List || rawList.isEmpty) continue;

        final validColumns = await _tableColumnsOn(db, table);
        if (validColumns.isEmpty) continue;

        for (final rawRow in rawList) {
          if (rawRow is! Map) continue;
          final cols = <String>[];
          final vars = <Variable<Object>>[];
          for (final entry in rawRow.entries) {
            final col = entry.key.toString();
            if (!validColumns.contains(col)) continue;
            cols.add(col);
            vars.add(_toVariable(_decodeValue(entry.value)));
          }
          if (cols.isEmpty) continue;
          final placeholders = List<String>.filled(cols.length, '?').join(', ');
          await db.customInsert(
            'INSERT OR REPLACE INTO $table (${cols.join(', ')}) VALUES ($placeholders)',
            variables: vars,
          );
        }
      }

      if (deleteArchiveAfterRestore) {
        await db.customStatement('DELETE FROM sync_workspace_archives WHERE workspace_key = ?', [workspaceKey]);
      }
    });

    await LibraryWatchStateStore(db).restoreAll();
    return true;
  }

  Future<void> clearLocalLibraryTables() async {
    await _userDb.transaction(() async {
      await _userDb.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in _deleteUserOrder) {
        await _userDb.customStatement('DELETE FROM $table');
      }
      await _userDb.bumpProjectionRev();
    });
    await db.transaction(() async {
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in _deleteLibraryOrder) {
        await db.customStatement('DELETE FROM $table');
      }
    });
  }

  Future<void> deleteArchive([String workspaceKey = localWorkspaceKey]) async {
    await db.customStatement('DELETE FROM sync_workspace_archives WHERE workspace_key = ?', [workspaceKey]);
  }

  Future<Set<String>> _tableColumnsOn(GeneratedDatabase database, String table) async {
    final info = await database.customSelect('PRAGMA table_info($table)').get();
    return {for (final row in info) row.read<String>('name')};
  }

  static Object? _encodeValue(Object? value) {
    if (value is Uint8List) {
      return {_bytesMarker: base64Encode(value)};
    }
    return value;
  }

  static Object? _decodeValue(Object? value) {
    if (value is Map && value.length == 1 && value[_bytesMarker] is String) {
      return Uint8List.fromList(base64Decode(value[_bytesMarker] as String));
    }
    return value;
  }

  static Variable<Object> _toVariable(Object? value) {
    if (value == null) return const Variable<Object>(null);
    if (value is int) return Variable.withInt(value);
    if (value is double) return Variable.withReal(value);
    if (value is bool) return Variable.withBool(value);
    if (value is Uint8List) return Variable.withBlob(value);
    return Variable.withString(value.toString());
  }
}
