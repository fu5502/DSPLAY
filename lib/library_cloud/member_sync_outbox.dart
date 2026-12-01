import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../library/library_watch_state_store.dart';
import '../media/work_identity.dart';
import 'cloud_api_client.dart';

/// One outstanding revision per work/episode and operation. Durable writes stage
/// entries atomically inside [UserDatabase] transactions before any network call.
class MemberSyncOutbox {
  MemberSyncOutbox(this.db, this.api, this.scope);

  final AppDatabase db;
  final CloudApiClient api;
  final String scope;

  UserDatabase get _userDb => db.userDb;

  Future<void>? _pending;
  bool _closed = false;

  Future<void> close() async {
    _closed = true;
    try {
      await _pending;
    } catch (_) {}
  }

  Future<void> drain() => _pending ??= _drain().whenComplete(() => _pending = null);

  static String _newOpId() {
    final rand = math.Random.secure();
    final buf = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buf.write(rand.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  static Future<void> put(
    AppDatabase db,
    String kind,
    String id,
    Map<String, dynamic> body, {
    String? scope,
  }) => putInUserDb(db.userDb, kind, id, body, scope: scope);

  static Future<void> putInUserDb(
    UserDatabase userDb,
    String kind,
    String id,
    Map<String, dynamic> body, {
    String? scope,
  }) async {
    final effectiveScope = scope ?? await userDb.activeScope();
    await userDb.customStatement(
      '''INSERT INTO user_sync_outbox(scope,kind,k,op,body,base_rev,failure)
        VALUES(?,?,?,?,?,0,NULL)
        ON CONFLICT(scope,kind,k) DO UPDATE SET op=excluded.op,body=excluded.body,failure=NULL''',
      [effectiveScope, kind, id, _newOpId(), jsonEncode(body)],
    );
  }

  static Future<bool> hasPending(AppDatabase db, String kind, String key, {String? scope}) =>
      hasPendingInUserDb(db.userDb, kind, key, scope: scope);

  static Future<bool> hasPendingInUserDb(UserDatabase userDb, String kind, String key, {String? scope}) async {
    final effectiveScope = scope ?? await userDb.activeMemberScope();
    if (effectiveScope == null) return false;
    final row = await userDb
        .customSelect(
          'SELECT 1 FROM user_sync_outbox WHERE scope=? AND kind=? AND k=? LIMIT 1',
          variables: [Variable.withString(effectiveScope), Variable.withString(kind), Variable.withString(key)],
        )
        .getSingleOrNull();
    return row != null;
  }

  static Future<String?> listKey(AppDatabase db, int id) async {
    final row = await (db.select(db.libraryLists)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row?.userListId;
  }

  static Future<void> stageWatchStateInUserDb(
    UserDatabase userDb, {
    required String scope,
    required WorkIdentity work,
    required int seasonNumber,
    required int episodeNumber,
    required UserWatchStateRow state,
    required bool favorite,
  }) async {
    final wk = work.cloudWorkKey;
    if (wk.isEmpty || wk.startsWith('cloud:')) return;
    final ep = episodeNumber >= 0;
    final coordsKey = jsonEncode([wk, ep ? seasonNumber : -1, ep ? episodeNumber : -1]);
    final payload = <String, dynamic>{
      'work_key': wk,
      if (ep) 'season_number': seasonNumber,
      if (ep) 'episode_number': episodeNumber,
      if (favorite)
        'favorite': state.favorite
      else ...{
        'position_ms': state.positionMs,
        'duration_ms': ?state.durationMs,
        'watched': state.watched,
        'play_count': state.playCount,
        'hidden_from_continue': state.hiddenFromContinue,
      },
    };
    await userDb.customStatement(
      '''INSERT INTO user_sync_outbox(scope,kind,k,op,body,base_rev,failure)
      VALUES(?,?,?,?,?,
        COALESCE((SELECT rev FROM user_watch_revisions WHERE scope=? AND k=?),0),
        NULL)
      ON CONFLICT(scope,kind,k) DO UPDATE SET op=excluded.op,body=excluded.body,failure=NULL''',
      [scope, favorite ? 'favorite' : 'progress', coordsKey, _newOpId(), jsonEncode(payload), scope, coordsKey],
    );
  }

  static Future<void> stageEntryInUserDb(
    UserDatabase userDb, {
    required String scope,
    required String listId,
    required String entryKey,
    required String workKey,
    required int seasonNumber,
    required int episodeNumber,
    int? sortOrder,
    required bool remove,
  }) async {
    final ep = episodeNumber >= 0;
    await putInUserDb(
      userDb,
      'entry',
      jsonEncode([listId, entryKey]),
      {
        'list': listId,
        'entry': entryKey,
        'remove': remove,
        'work_key': workKey,
        if (ep) 'season_number': seasonNumber,
        if (ep) 'episode_number': episodeNumber,
        'sort_order': ?sortOrder,
      },
      scope: scope,
    );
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

  static String coords(Map p) => jsonEncode([p['work_key'], p['season_number'] ?? -1, p['episode_number'] ?? -1]);

  static Future<void> observe(AppDatabase db, String? scope, Map p) => observeInUserDb(db.userDb, scope, p);

  static Future<void> observeInUserDb(UserDatabase userDb, String? scope, Map p) async {
    if (scope == null || p['work_key'] == null || p['updated_at'] == null) return;
    await userDb.customStatement(
      'INSERT INTO user_watch_revisions(scope,k,rev) VALUES(?,?,?) ON CONFLICT(scope,k) DO UPDATE SET rev=MAX(rev,excluded.rev)',
      [scope, coords(p), p['updated_at']],
    );
  }

  Future<void> _drain() async {
    while (!_closed) {
      final rows = await _userDb
          .customSelect(
            "SELECT * FROM user_sync_outbox WHERE scope=? AND failure IS NULL ORDER BY CASE kind WHEN 'list' THEN 0 ELSE 1 END,rowid LIMIT 50",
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
          await _userDb.customStatement(
            'UPDATE user_sync_outbox SET failure=? WHERE scope=? AND kind=? AND k=? AND op=?',
            [error.errorCode, scope, kind, k, op],
          );
          continue;
        }
        if (_closed) return;
        final ackedProgress = await _userDb.transaction<Map<String, dynamic>?>(() async {
          final count = await _userDb.customUpdate(
            'DELETE FROM user_sync_outbox WHERE scope=? AND kind=? AND k=? AND op=?',
            variables: [scope, kind, k, op].map(Variable.withString).toList(),
            updates: {_userDb.userSyncOutbox},
          );
          final p = record;
          if (p == null) return null;
          await observeInUserDb(_userDb, scope, p);
          if (count == 0) {
            if (p['applied'] == false) return null;
            await _userDb.customStatement(
              'UPDATE user_sync_outbox SET base_rev=? WHERE scope=? AND kind=? AND k=? AND base_rev=?',
              [p['updated_at'], scope, kind, k, row.data['base_rev']],
            );
            return null;
          }
          return p;
        });

        if (ackedProgress != null && !_closed) {
          final wk = body['work_key'] as String;
          final seasonNum = body.containsKey('episode_number') ? (body['season_number'] as num?)?.toInt() ?? -1 : -1;
          final episodeNum = body.containsKey('episode_number') ? (body['episode_number'] as num?)?.toInt() ?? -1 : -1;
          await LibraryWatchStateStore(db).applyRemoteProgressByKey(
            workKey: wk,
            seasonNumber: seasonNum,
            episodeNumber: episodeNum,
            positionMs: ackedProgress['position_ms'] as int,
            durationMs: ackedProgress['duration_ms'] as int?,
            watched: ackedProgress['watched'] == true,
            playCount: ackedProgress['play_count'] as int? ?? 0,
            lastPlayedAt: ackedProgress['last_played_at'] as int?,
            hiddenFromContinue: ackedProgress['hidden_from_continue'] == true,
            updatedAt: ackedProgress['updated_at'] as int,
            scope: scope,
            acceptAcknowledgement: true,
          );
        }
      }
    }
  }
}
