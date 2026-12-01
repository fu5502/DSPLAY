import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'library_watch_state_store.dart';
import 'media_document_schema.dart';
import 'member_source_store.dart';

/// Coordinates account-scoped catalog/sync tables in [AppDatabase] with the
/// natively-scoped durable user truth in [UserDatabase].
///
/// Personal rows (`user_watch_states`, `user_lists`, `user_list_entries`,
/// `user_kv_entries`, `user_sync_outbox`) live natively partitioned by `scope`
/// inside `ttplay_user.db` — switching accounts never copies shadow tables; it
/// simply switches the active scope and re-projects into `ttplay_library.db`.
class LibraryAccountState {
  LibraryAccountState(this.db);

  final AppDatabase db;
  UserDatabase get _userDb => db.userDb;
  static const guest = UserDatabase.guestScope;

  static Future<void> createSchema(AppDatabase db) async {
    await MemberSourceStore.createSchema(db);
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS cloud_catalog_items (item_id INTEGER PRIMARY KEY REFERENCES library_catalog_entries(id) ON DELETE CASCADE)',
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS member_mount_owners (local_id TEXT PRIMARY KEY REFERENCES mounts(id) ON DELETE CASCADE, scope TEXT NOT NULL, source_key TEXT, range_key TEXT, config_rev INTEGER NOT NULL DEFAULT 0, synced_config_rev INTEGER NOT NULL DEFAULT -1)',
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS member_library_device(singleton INTEGER PRIMARY KEY CHECK(singleton=1), id TEXT NOT NULL)',
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS member_portable_credentials(scope TEXT NOT NULL, range_key TEXT NOT NULL, body TEXT NOT NULL, op TEXT, base_rev INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(scope,range_key))',
    );
    await db.customStatement(
      """CREATE TRIGGER IF NOT EXISTS member_source_updated AFTER UPDATE OF display_name,kind,config_json,secrets ON mounts
      BEGIN UPDATE member_mount_owners SET config_rev=config_rev+1 WHERE local_id=NEW.id; END""",
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS member_sync_active (singleton INTEGER PRIMARY KEY CHECK(singleton=1), scope TEXT NOT NULL)',
    );
    await db.customStatement(
      """CREATE TRIGGER IF NOT EXISTS member_mount_created AFTER INSERT ON mounts
      WHEN NEW.id NOT GLOB 'member:*' AND NEW.id NOT GLOB 'cloud:*'
      BEGIN INSERT OR IGNORE INTO member_mount_owners(local_id,scope) SELECT NEW.id,scope FROM member_sync_active; END""",
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS member_sync_records (scope TEXT NOT NULL,kind TEXT NOT NULL,k TEXT NOT NULL,rev INTEGER NOT NULL DEFAULT 0,applied_rev INTEGER NOT NULL DEFAULT 0,local_digest TEXT,body TEXT,dirty INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(scope,kind,k))',
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS member_sync_cursor (scope TEXT PRIMARY KEY,rev INTEGER NOT NULL)',
    );
    await createMediaSchema(db);
  }

  Future<int> pruneEmptyProjectedItems() async {
    return db.transaction(() async {
      final deletedLeafs = await db.customUpdate(
        "DELETE FROM library_catalog_entries WHERE id IN (SELECT item_id FROM cloud_catalog_items) AND kind IN ('movie', 'episode') AND NOT EXISTS "
        "(SELECT 1 FROM library_files f WHERE f.item_id = library_catalog_entries.id AND f.role = 'video')",
        updates: {db.libraryItems},
        updateKind: UpdateKind.delete,
      );
      final deletedSeasons = await db.customUpdate(
        "DELETE FROM library_catalog_entries WHERE id IN (SELECT item_id FROM cloud_catalog_items) AND kind = 'season' AND NOT EXISTS "
        '(SELECT 1 FROM library_catalog_entries c WHERE c.parent_id = library_catalog_entries.id)',
        updates: {db.libraryItems},
        updateKind: UpdateKind.delete,
      );
      final deletedShows = await db.customUpdate(
        "DELETE FROM library_catalog_entries WHERE id IN (SELECT item_id FROM cloud_catalog_items) AND kind = 'show' AND NOT EXISTS "
        '(SELECT 1 FROM library_catalog_entries c WHERE c.parent_id = library_catalog_entries.id)',
        updates: {db.libraryItems},
        updateKind: UpdateKind.delete,
      );
      return deletedLeafs + deletedSeasons + deletedShows;
    });
  }

  /// Seals [scope]'s pending outbox rows in [UserDatabase] and marks the scope
  /// as known. No table copying is needed because personal tables are natively
  /// partitioned by `scope`.
  Future<void> save(String scope) async {
    await _userDb.protectPendingOutbox(scope, lock: true);
    await _userDb.markScopeKnown(scope);
  }

  Future<bool> has(String scope) => _userDb.hasScope(scope);

  /// Unlocks [scope]'s pending outbox rows, activates [scope] in both databases,
  /// and projects [scope]'s personal state into `ttplay_library.db`.
  Future<void> restore(String scope) async {
    await _userDb.protectPendingOutbox(scope, lock: false);
    await _userDb.setActiveScope(scope);
    await db.syncActiveScopeMirrorFromUserDb();
    await LibraryWatchStateStore(db).reconcileProjection(force: true);
    db.markTablesUpdated([
      db.libraryLists,
      db.libraryListItems,
      db.libraryUserStates,
    ]);
  }

  Future<void> removeCloudCatalog() async {
    final originals = await db.customSelect('''SELECT m.id,m.config_json,m.display_name FROM mounts m
      JOIN member_mount_owners o ON o.local_id=m.id JOIN member_sync_active a ON a.scope=o.scope
      WHERE m.id NOT GLOB 'member:*' ''').get();
    for (final row in originals) {
      final config = jsonDecode(row.read<String>('config_json')) as Map<String, dynamic>;
      final selection = config.remove('reportedFolderSelection') as Map?;
      if (selection == null) continue;
      final name = config.remove('reportedDisplayName') ?? row.data['display_name'];
      for (final (key, field) in [('includePaths', 'includes'), ('excludePaths', 'excludes')]) {
        final paths = selection[field] as List;
        if (paths.isEmpty) {
          config.remove(key);
        } else {
          config[key] = paths;
        }
      }
      await db.customStatement('UPDATE mounts SET config_json=?,display_name=? WHERE id=?', [
        jsonEncode(config),
        name,
        row.data['id'],
      ]);
    }
    await db.customUpdate(
      "DELETE FROM mounts WHERE id GLOB 'cloud:*' OR id GLOB 'member:*'",
      updates: {db.mounts, db.libraryFiles},
    );
    // Keep a projected title and its ancestors if this device subsequently
    // acquired a local file for it. Local titles never need reconstructing.
    await db.customUpdate(
      '''
      WITH RECURSIVE keep(id) AS (
        SELECT item_id FROM library_files WHERE item_id IS NOT NULL
        UNION SELECT i.parent_id FROM library_catalog_entries i JOIN keep ON i.id=keep.id WHERE i.parent_id IS NOT NULL
        UNION SELECT i.show_id FROM library_catalog_entries i JOIN keep ON i.id=keep.id WHERE i.show_id IS NOT NULL
      ) DELETE FROM library_catalog_entries WHERE id IN (SELECT item_id FROM cloud_catalog_items)
        AND id NOT IN (SELECT id FROM keep)
    ''',
      updates: {db.libraryItems, db.libraryListItems, db.libraryWorkBindings, db.libraryUserStates},
    );
    await db.customStatement('UPDATE member_media_links SET needs_apply=1 WHERE scope IN (SELECT scope FROM member_sync_active)');
    await db.customStatement('DELETE FROM cloud_catalog_items');
    await db.customStatement(
      'UPDATE member_sync_records SET dirty=1 WHERE body IS NOT NULL AND scope IN (SELECT scope FROM member_sync_active)',
    );
    await _userDb.customStatement(
      "DELETE FROM user_state_meta WHERE key GLOB '${UserDatabase.metaCloudSeqPrefix}*'",
    );
  }
}
