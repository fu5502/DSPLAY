import 'dart:convert';
import 'package:drift/drift.dart';
import '../database/app_database.dart';
import '../library/library_watch_state_store.dart';
import 'cloud_api_client.dart';

/// One outstanding revision per work/episode and operation. The player stages
/// this inside its local write transaction, before any network request.
class MemberSyncOutbox {
  MemberSyncOutbox(this.db, this.api, this.scope);
  final AppDatabase db;
  final CloudApiClient api;
  final String scope;
  Future<void>? _pending;
  bool _closed = false;
  Future<void> close() async {
    _closed = true;
    try {
      await _pending;
    } catch (_) {}
  }

  Future<void> drain() => _pending ??= _drain().whenComplete(() => _pending = null);

  static Future<void> put(AppDatabase db, String kind, String id, Map<String, dynamic> body) => db.customStatement(
    """INSERT INTO member_sync_outbox(scope,kind,k,op,body,base_rev)
      VALUES(COALESCE((SELECT scope FROM member_sync_active),'guest'),?,?,lower(hex(randomblob(16))),?,0)
      ON CONFLICT(scope,kind,k) DO UPDATE SET op=excluded.op,body=excluded.body,failure=NULL""",
    [kind, id, jsonEncode(body)],
  );

  static Future<bool> hasPending(AppDatabase db, String kind, String key) async =>
      await db
          .customSelect(
            "SELECT 1 FROM member_sync_outbox WHERE scope=(SELECT scope FROM member_sync_active) AND kind=? AND k=?",
            variables: [Variable.withString(kind), Variable.withString(key)],
          )
          .getSingleOrNull() !=
      null;

  static Future<String?> listKey(AppDatabase db, int id) async =>
      (await (db.select(db.librarySettings)..where((t) => t.key.equals('cloud-list-id:$id'))).getSingleOrNull())?.value;

  static Future<void> stageEntry(AppDatabase db, int listId, int itemId, {required bool remove}) async {
    final list = await listKey(db, listId);
    if (list == null) return;
    final row = await db
        .customSelect(
          """SELECT COALESCE(s.work_key,i.work_key) wk,i.kind,i.season_number,i.episode_number,l.sort_order
      FROM library_catalog_entries i LEFT JOIN library_catalog_entries s ON s.id=i.show_id LEFT JOIN library_list_items l ON l.item_id=i.id AND l.list_id=? WHERE i.id=?""",
          variables: [Variable.withInt(listId), Variable.withInt(itemId)],
        )
        .getSingleOrNull();
    final wk = row?.readNullable<String>('wk');
    if (row == null || wk == null) return;
    final ep = row.data['kind'] == 'episode';
    final entry = ep ? '$wk:s${row.data['season_number']}:e${row.data['episode_number']}' : wk;
    await put(db, 'entry', jsonEncode([list, entry]), {
      'list': list,
      'entry': entry,
      'remove': remove,
      'work_key': wk,
      if (ep) 'season_number': row.data['season_number'],
      if (ep) 'episode_number': row.data['episode_number'],
      'sort_order': ?row.data['sort_order'],
    });
  }

  Future<void> _send(String kind, Map<String, dynamic> body) async {
    final remove = body['remove'] == true;
    String url;
    if (kind == 'kv') {
      url =
          '/api/v1/kv/${[body['scope'], body['namespace'], body['key']].map((e) => Uri.encodeComponent(e as String)).join('/')}';
      if (!remove) {
        await api.putJson(url, body: {'work_key': ?body['work_key'], 'value': body['value']});
        return;
      }
    } else if (kind == 'list') {
      url = '/api/v1/lists/${body['client_id']}';
      if (!remove) {
        await api.postJson('/api/v1/lists', body: body);
        return;
      }
    } else {
      url = '/api/v1/lists/${Uri.encodeComponent(body['list'] as String)}/entries';
      if (!remove) {
        await api.postJson(
          url,
          body: {
            for (final k in ['work_key', 'season_number', 'episode_number', 'sort_order']) k: ?body[k],
          },
        );
        return;
      }
      url = '$url/${Uri.encodeComponent(body['entry'] as String)}';
    }
    try {
      await api.deleteJson(url);
    } on CloudApiException catch (e) {
      if (!e.isNotFound) rethrow;
    }
  }

  static Future<void> stage(AppDatabase db, int item, bool favorite) async {
    final row = await db
        .customSelect(
          """SELECT COALESCE(s.work_key,i.work_key) AS wk,i.kind,i.season_number,i.episode_number,
      u.* FROM library_catalog_entries i JOIN library_user_states u ON i.id=u.item_id LEFT JOIN library_catalog_entries s ON s.id=i.show_id WHERE i.id=?""",
          variables: [Variable.withInt(item)],
        )
        .getSingleOrNull();
    if (row == null) return;
    final wk = row.readNullable<String>('wk');
    if (wk == null || wk.startsWith('cloud:')) return;
    final ep = row.data['kind'] == 'episode';
    final coords = [wk, ep ? row.data['season_number'] ?? -1 : -1, ep ? row.data['episode_number'] ?? -1 : -1];
    final payload = <String, dynamic>{
      'work_key': wk,
      if (ep) 'season_number': coords[1],
      if (ep) 'episode_number': coords[2],
      if (favorite)
        'favorite': row.data['favorite'] == 1
      else ...{
        'position_ms': row.data['position_ms'],
        'duration_ms': ?row.data['duration_ms'],
        'watched': row.data['watched'] == 1,
        'play_count': row.data['play_count'],
        'hidden_from_continue': row.data['hidden_from_continue'] == 1,
      },
    };
    await db.customStatement(
      """INSERT INTO member_sync_outbox(scope,kind,k,op,body,base_rev)
      SELECT COALESCE((SELECT scope FROM member_sync_active),'guest'),?,?,lower(hex(randomblob(16))),?,
        COALESCE((SELECT rev FROM member_watch_revisions WHERE scope=(SELECT scope FROM member_sync_active) AND k=?),0)
      ON CONFLICT(scope,kind,k) DO UPDATE SET op=excluded.op,body=excluded.body,failure=NULL""",
      [favorite ? 'favorite' : 'progress', jsonEncode(coords), jsonEncode(payload), jsonEncode(coords)],
    );
  }

  static String coords(Map p) => jsonEncode([p['work_key'], p['season_number'] ?? -1, p['episode_number'] ?? -1]);
  static Future<void> observe(AppDatabase db, String? scope, Map p) async {
    if (scope == null || p['work_key'] == null || p['updated_at'] == null) return;
    await db.customStatement(
      'INSERT INTO member_watch_revisions VALUES(?,?,?) ON CONFLICT(scope,k) DO UPDATE SET rev=MAX(rev,excluded.rev)',
      [scope, coords(p), p['updated_at']],
    );
  }

  Future<void> _drain() async {
    while (!_closed) {
      final rows = await db
          .customSelect(
            "SELECT * FROM member_sync_outbox WHERE scope=? AND failure IS NULL ORDER BY CASE kind WHEN 'list' THEN 0 ELSE 1 END,rowid LIMIT 50",
            variables: [Variable.withString(scope)],
          )
          .get();
      if (rows.isEmpty) return;
      for (final row in rows) {
        if (_closed) return;
        final body = jsonDecode(row.read<String>('body')) as Map<String, dynamic>;
        final kind = row.read<String>('kind'), k = row.read<String>('k'), op = row.read<String>('op');
        Map<String, dynamic>? record;
        try {
          if (kind == 'kv' || kind == 'list' || kind == 'entry') {
            await _send(kind, body);
          } else if (kind == 'favorite') {
            final path = '/api/v1/favorites/${Uri.encodeComponent(body['work_key'] as String)}';
            if (body['favorite'] == true) {
              await api.putJson(path);
            } else {
              await api.deleteJson(path);
            }
          } else {
            final res = await api.postJson(
              '/api/v1/progress',
              body: {...body, 'mutation_id': op, 'base_updated_at': row.read<int>('base_rev')},
            );
            record = (res['progress'] as Map).cast<String, dynamic>();
          }
        } on CloudApiException catch (error) {
          if (error.statusCode != 400 && !error.isForbidden) rethrow;
          await db.customStatement(
            'UPDATE member_sync_outbox SET failure=? WHERE scope=? AND kind=? AND k=? AND op=?',
            [error.errorCode, scope, kind, k, op],
          );
          continue;
        }
        if (_closed) return;
        await db.transaction(() async {
          final count = await db.customUpdate(
            'DELETE FROM member_sync_outbox WHERE scope=? AND kind=? AND k=? AND op=?',
            variables: [scope, kind, k, op].map(Variable.withString).toList(),
          );
          final p = record;
          if (p == null) return;
          await observe(db, scope, p);
          if (count == 0) {
            if (p['applied'] == false) return;
            await db.customStatement(
              'UPDATE member_sync_outbox SET base_rev=? WHERE scope=? AND kind=? AND k=? AND base_rev=?',
              [p['updated_at'], scope, kind, k, row.data['base_rev']],
            );
            return;
          }
          final wk = body['work_key'] as String;
          final itemKey = body.containsKey('episode_number')
              ? '$wk:s${body['season_number']}:e${body['episode_number']}'
              : wk;
          final item = await (db.select(db.libraryItems)..where((t) => t.workKey.equals(itemKey))).getSingleOrNull();
          if (item != null) {
            await LibraryWatchStateStore(db).applyRemoteProgress(
              item: item,
              positionMs: p['position_ms'] as int,
              durationMs: p['duration_ms'] as int?,
              watched: p['watched'] == true,
              playCount: p['play_count'] as int? ?? 0,
              lastPlayedAt: p['last_played_at'] as int?,
              hiddenFromContinue: p['hidden_from_continue'] == true,
              updatedAt: p['updated_at'] as int,
              acceptAcknowledgement: true,
            );
          }
        });
      }
    }
  }
}
