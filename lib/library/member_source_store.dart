import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../connection/connection.dart';
import '../database/app_database.dart';
import '../services/credential_vault.dart';

/// Device-side editable subscriptions and server bookmarks. Device tokens live
/// exclusively in the connection registry. The account log contains ciphertext.
class MemberSourceStore {
  const MemberSourceStore(this.db);
  final AppDatabase db;
  static const table = 'member_source_configs';

  static Future<void> createSchema(AppDatabase db) => db.customStatement('''
    CREATE TABLE IF NOT EXISTS member_source_configs (
      scope TEXT NOT NULL, kind TEXT NOT NULL, id TEXT NOT NULL, body TEXT,
      op TEXT, origin_scope TEXT, server_key TEXT, revision INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY(scope,kind,id), UNIQUE(scope,kind,server_key)
    )''');

  static String playlistId(String url) => 'iptv-${sha256.convert(utf8.encode(url.trim()))}';

  Future<String> activeScope() async =>
      (await db.customSelect('SELECT scope FROM member_sync_active').getSingleOrNull())?.read<String>('scope') ??
      'guest';

  Stream<Set<TableUpdate>> get changes => db.tableUpdates(const TableUpdateQuery.onTableName(table));
  void notify() => db.notifyUpdates({const TableUpdate(table)});

  Future<List<Map<String, dynamic>>> list(String scope, String kind, {bool includeDevice = false}) async {
    final rows = await db
        .customSelect(
          """SELECT body FROM member_source_configs s WHERE kind=? AND body IS NOT NULL AND
             (scope=? OR (? AND scope='guest' AND NOT EXISTS(SELECT 1 FROM member_source_configs a
             WHERE a.scope=? AND a.kind=s.kind AND a.id=s.id))) ORDER BY id""",
          variables: [
            Variable.withString(kind),
            Variable.withString(scope),
            Variable.withBool(includeDevice),
            Variable.withString(scope),
          ],
        )
        .get();
    final results = <Map<String, dynamic>>[];
    for (final row in rows) {
      final decoded = await CredentialVault.reveal(row.read<String>('body'));
      if (decoded != null) results.add(jsonDecode(decoded) as Map<String, dynamic>);
    }
    return results;
  }

  static String bookmarkUrl(String value) {
    final uri = Uri.parse(value);
    if (uri.userInfo.isEmpty && !uri.hasQuery && !uri.hasFragment) return value;
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: uri.path).toString();
  }

  Future<void> putConnection(JellyfinConnection c) => put('connection', c.id, {
    'id': c.id,
    'kind': c.kind.id,
    'name': c.serverName,
    'urls': [for (final url in c.baseUrls) bookmarkUrl(url)],
    'server': c.serverMachineId,
    'user': c.userId,
    'username': c.userName,
  }, acquireOnDevice: true);

  /// The token-bearing half of a connection: everything another device needs to
  /// use this server without signing in again.
  ///
  /// Kept in its own record instead of the bookmark so the restore list can
  /// show `待授权` for a bookmark whose authorization has not synced yet, and so
  /// removing a connection removes its credential in the same step. The payload
  /// is sealed by [CredentialVault] here and end-to-end encrypted by
  /// [MemberLibrarySync] before it reaches the account.
  Future<void> putAuthorization(JellyfinConnection c) {
    // An empty token means this device could not reveal the credential (vault
    // locked, restored backup, racing isolates) — not that the user revoked
    // it. Turning that into a tombstone would delete the account's copy on
    // every device, so deletions only ever come from an explicit `put(null)`.
    if (c.accessToken.isEmpty) return Future<void>.value();
    return put('authorization', c.id, {'id': c.id, 'kind': c.kind.id, 'connection': c.toConfigJson()});
  }

  /// Sealed authorization records for [scope], keyed by connection id.
  Future<Map<String, Map<String, dynamic>>> authorizations(String scope) async {
    final entries = await list(scope, 'authorization');
    return {
      for (final entry in entries)
        if (entry['id'] is String) entry['id'] as String: entry,
    };
  }

  Future<void> put(
    String kind,
    String id,
    Map<String, dynamic>? payload, {
    String? expectedScope,
    bool acquireOnDevice = false,
  }) => db.transaction(() async {
    final scope = await activeScope();
    if (expectedScope != null && scope != expectedScope) throw StateError('账号已切换');
    final clear = payload == null ? null : jsonEncode(payload);
    final previous = await db
        .customSelect(
          'SELECT body FROM member_source_configs WHERE scope=? AND kind=? AND id=?',
          variables: [Variable.withString(scope), Variable.withString(kind), Variable.withString(id)],
        )
        .getSingleOrNull();

    final oldBody = previous?.readNullable<String>('body');
    if (previous != null &&
        ((clear == null && oldBody == null) ||
            (clear != null && oldBody != null && await CredentialVault.reveal(oldBody) == clear))) {
      return;
    }
    final body = clear == null ? null : await CredentialVault.protect(clear);

    await db.customStatement(
      '''INSERT INTO member_source_configs(scope,kind,id,body,op) VALUES(?,?,?,?,?)
      ON CONFLICT(scope,kind,id) DO UPDATE SET body=excluded.body,op=excluded.op''',
      [scope, kind, id, body, const Uuid().v4()],
    );
    if (scope != 'guest') {
      if (acquireOnDevice && body != null) {
        await db.customStatement(
          """INSERT INTO member_source_configs(scope,kind,id,body,origin_scope) VALUES('guest',?,?,?,?)
              ON CONFLICT(scope,kind,id) DO UPDATE SET body=excluded.body WHERE origin_scope=excluded.origin_scope""",
          [kind, id, body, scope],
        );
      } else {
        await db.customStatement(
          "UPDATE member_source_configs SET body=? WHERE scope='guest' AND origin_scope=? AND kind=? AND id=?",
          [body, scope, kind, id],
        );
      }
    }
    notify();
  });

  Future<void> importGuest(String scope, {required bool includeUnowned}) async {
    await db.customStatement(
      '''INSERT INTO member_source_configs(scope,kind,id,body,op)
      SELECT ?,kind,id,body,op FROM member_source_configs WHERE scope='guest' AND op IS NOT NULL AND (origin_scope=? OR (? AND origin_scope IS NULL))
      ON CONFLICT(scope,kind,id) DO UPDATE SET body=excluded.body,op=excluded.op''',
      [scope, scope, includeUnowned ? 1 : 0],
    );
    await db.customStatement(
      "UPDATE member_source_configs SET op=NULL,origin_scope=? WHERE scope='guest' AND op IS NOT NULL AND (origin_scope=? OR (? AND origin_scope IS NULL))",
      [scope, scope, includeUnowned ? 1 : 0],
    );
    notify();
  }
}
