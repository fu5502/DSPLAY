import 'dart:convert';
import 'dart:collection';

import 'package:drift/drift.dart';
import 'package:collection/collection.dart';
import '../connection/connection.dart';
import '../database/app_database.dart';
import '../library/deterministic_keys.dart';
import '../library/media_document_schema.dart';
import '../library/member_source_store.dart';
import '../media/media_browser_dialect.dart';
import '../services/credential_vault.dart';
import '../storage/drivers/quark_storage_driver.dart';
import '../storage/mount_manager.dart';
import '../storage/storage_mount.dart';
import '../utils/app_logger.dart';
import 'cloud_api_client.dart';
import 'cloud_keyring.dart';

part 'member_media_documents.dart';

/// Account sources, credentials, and movie/show documents.
/// A persisted digest suppresses unchanged uploads, including a retry whose
/// acknowledgement was lost. Server revisions arbitrate competing edits.
class MemberLibrarySync {
  MemberLibrarySync(this.db, this.mounts, this.api, this.scope, this.device, this.key);
  final AppDatabase db;
  final MountManager mounts;
  final CloudApiClient api;
  final String scope, device;
  final Uint8List key;
  static const _equality = DeepCollectionEquality();
  static const endpoint = '/api/v1/account/library';
  Future<void>? _running;
  bool _pendingConfigRefresh = false;
  bool _closed = false;
  bool changed = false;
  String? lastMatchConflict;

  Future<void> run({bool refreshConfig = false}) {
    if (refreshConfig) _pendingConfigRefresh = true;
    return _running ??= _drainRuns().whenComplete(() => _running = null);
  }

  Future<void> _drainRuns() async {
    changed = false;
    while (true) {
      final wantConfig = _pendingConfigRefresh;
      _pendingConfigRefresh = false;
      await _run(refreshConfig: wantConfig);
      if (!_pendingConfigRefresh) break;
    }
  }

  Future<void> close() async {
    _closed = true;
    try {
      await _running;
    } catch (_) {
      /* A disconnected request can be retried on the next login. */
    }
  }

  void _check() {
    if (_closed) throw StateError('Account session closed');
  }

  String _hash(Object value) => CloudKeyring.computeIdentityKey(key, jsonEncode([scope, value]));
  String _aad(String kind, String id) => 'account-library:v1:$scope:$kind:$id';

  /// Records sealed under a different namespace (a build that hashed another
  /// server URL) or with another key cannot be applied. They are skipped, not
  /// thrown, so one foreign record cannot wedge the whole sync.
  final Set<String> _skipLogged = <String>{};
  void _logSkip(String kind, String key, Object error, StackTrace stackTrace) {
    if (!_skipLogged.add('$kind:$key')) return;
    appLogger.w('Skipping unreadable $kind record $key', error: error, stackTrace: stackTrace);
  }

  Future<Map<String, dynamic>> _decryptDocument(
    String ciphertextB64,
    String kind,
    String id, {
    bool compressed = false,
  }) => CloudKeyring.decryptCredentialJson(
    masterKey: key,
    ciphertextB64: ciphertextB64,
    aad: _aad(kind, id),
    compressed: compressed,
  );

  Future<List<QueryRow>> _rows(String sql, [List<String> args = const []]) =>
      db.customSelect(sql, variables: args.map(Variable.withString).toList()).get();

  Future<void> _run({bool refreshConfig = false}) async {
    _check();
    // The active scope is device-wide and otherwise only changes on login, so
    // make sure this sync's scope is the one the stores project from.
    await db.customStatement('INSERT OR REPLACE INTO member_sync_active(singleton,scope) VALUES(1,?)', [scope]);
    await db.customStatement('INSERT OR IGNORE INTO member_library_device VALUES(1,?)', [device]);
    if (refreshConfig) await _publishAuthorizations();
    final originDevice = (await _rows(
      'SELECT id FROM member_library_device WHERE singleton=1',
    )).single.read<String>('id');
    final owners = await _rows('SELECT * FROM member_mount_owners WHERE scope=? AND config_rev!=synced_config_rev', [
      scope,
    ]);
    final edits = await _rows(
      'SELECT range_key,body,op,base_rev FROM member_portable_credentials WHERE scope=? AND op IS NOT NULL',
      [scope],
    );
    final cache = <String, QueryRow>{
      if (owners.isNotEmpty || edits.isNotEmpty)
        for (final row in await _rows(
          "SELECT kind,k,rev,local_digest FROM member_sync_records WHERE scope=? AND kind IN ('mount','range','folder','credential')",
          [scope],
        ))
          '${row.data['kind']}:${row.data['k']}': row,
    };
    await _pull();
    final pending = <Map<String, dynamic>>[];
    Future<void> offer(String kind, String id, Map<String, dynamic> payload, {String? edit, int? base}) async {
      final digest = _hash([kind, id, payload]);
      final row = cache['$kind:$id'];
      if (edit == null && row?.data['local_digest'] == digest) return;
      pending.add({
        'kind': kind,
        'key': id,
        'digest': digest,
        'revision': base ?? row?.data['rev'] ?? 0,
        'ciphertext': await CloudKeyring.encryptCredentialJson(masterKey: key, payload: payload, aad: _aad(kind, id)),
        '_edit': ?edit,
      });
    }

    final editedCredentials = <String>{};
    for (final edit in edits) {
      final clear = await CredentialVault.reveal(edit.read<String>('body'));
      if (clear == null) throw StateError('本机凭据修改无法解锁');
      final rangeKey = edit.read<String>('range_key');
      editedCredentials.add(rangeKey);
      await offer(
        'credential',
        rangeKey,
        jsonDecode(clear) as Map<String, dynamic>,
        edit: edit.read<String>('op'),
        base: edit.read<int>('base_rev'),
      );
    }
    for (final owner in owners) {
      _check();
      final m = await mounts.registry.get(owner.read<String>('local_id'));
      if (m == null) continue;
      var source = owner.readNullable<String>('source_key');
      var authenticatedUid = m.kind == StorageKind.quark ? DeterministicKeys.extractQuarkUid(m) : null;
      if (m.kind == StorageKind.webdav || m.kind == StorageKind.smb || m.kind == StorageKind.oauthDrive) {
        source = _hash(['source', DeterministicKeys.canonicalSourceKey(m)]);
      }
      if (m.kind == StorageKind.quark && authenticatedUid != null) {
        source = _hash([
          'source',
          ['quark', authenticatedUid],
        ]);
      }
      if (source == null) {
        Object origin = [originDevice, m.id];
        if (m.kind == StorageKind.quark) {
          final driver = authenticatedUid == null && m.secret(MountKeys.secretCookie) != null
              ? mounts.driverFor(m)
              : null;
          if (driver is QuarkStorageDriver) {
            try {
              final uid = (await driver.accountInfo()).uid;
              if (uid != null && uid.trim().isNotEmpty && uid != '0') {
                authenticatedUid = uid;
                origin = ['quark', uid];
              }
            } catch (_) {
              /* Independent sources remain distinct without a verified account. */
            }
          }
        }
        source = _hash(['source', origin]);
      }
      final range = _hash([
        'range',
        source,
        m.kind == StorageKind.quark
            ? m.configString(MountKeys.rootFolderId) ?? '0'
            : m.kind == StorageKind.smb
            ? m.configString(MountKeys.rootPath) ?? '/'
            : '/',
      ]);
      await db.customStatement('UPDATE member_mount_owners SET source_key=?,range_key=? WHERE local_id=? AND scope=?', [
        source,
        range,
        m.id,
        scope,
      ]);
      final restored = m.id.startsWith('member:');
      if (!restored || m.config.containsKey('editedName')) {
        await offer('mount', source, {
          'kind': m.kind.id,
          'name': m.displayName,
          if (m.kind == StorageKind.local) 'origin_device': originDevice,
          if (m.kind == StorageKind.quark) 'account_uid': ?authenticatedUid,
        });
      }
      if (!restored) {
        final config = <String, dynamic>{
          if (m.kind == StorageKind.oauthDrive)
            for (final k in [
              MountKeys.driveProvider,
              MountKeys.driveServer,
              MountKeys.driveAccount,
              MountKeys.driveAccountLabel,
              MountKeys.driveRoot,
              MountKeys.driveFolder,
            ])
              if (m.config[k] != null) k: m.config[k],
          for (final k in [MountKeys.rootFolderId, MountKeys.rootFolderPath, MountKeys.quarkMode])
            if (m.kind == StorageKind.quark && m.config[k] != null) k: m.config[k],
        };
        await offer('range', range, {'source': source, 'kind': m.kind.id, 'config': config});
      }
      final contribution = m.config['reportedFolderSelection'] as Map?;
      if (m.kind != StorageKind.local && (!restored || contribution != null)) {
        final selection = contribution ?? m.folderSelection;
        final includes = List<String>.from(selection['includes'] as List);
        final excludes = List<String>.from(selection['excludes'] as List);
        await offer('folder', _hash(['folders', range, originDevice]), {
          'range': range,
          'includes': includes.isEmpty ? ['/'] : (includes..sort()),
          'excludes': excludes.isEmpty ? <String>[] : (excludes..sort()),
        });
      }
      if (!restored && m.hasSyncableCredentials && !editedCredentials.contains(range)) {
        final credPayload = m.portableCredentials();
        if (m.kind == StorageKind.quark && authenticatedUid != null) {
          final secretsMap = credPayload['secrets'] as Map<String, dynamic>;
          secretsMap['verifiedAccountUid'] ??= authenticatedUid;
        }
        await offer('credential', range, credPayload);
      }
    }
    for (var i = 0; i < pending.length; i += 100) {
      _check();
      final batch = pending.skip(i).take(100).toList();
      final reply = await api.postJson(
        endpoint,
        body: {
          'items': [for (final v in batch) Map.of(v)..remove('_edit')],
        },
      );
      final acks = reply['acks'] as List;
      if (acks.length != batch.length) throw const FormatException('Incomplete configuration acknowledgement');
      _check();
      await db.transaction(() async {
        for (var j = 0; j < batch.length; j++) {
          final v = batch[j];
          if (v['_edit'] != null) {
            await db.customStatement(
              'UPDATE member_portable_credentials SET op=NULL WHERE scope=? AND range_key=? AND op=?',
              [scope, v['key'], v['_edit']],
            );
          }
          if (v['_edit'] != null) {
            await db.customStatement(
              "UPDATE member_sync_records SET dirty=1 WHERE scope=? AND kind='credential' AND k=?",
              [scope, v['key']],
            );
          }
          await db.customStatement(
            'INSERT INTO member_sync_records(scope,kind,k,local_digest) VALUES(?,?,?,?) ON CONFLICT(scope,kind,k) DO UPDATE SET local_digest=excluded.local_digest',
            [scope, v['kind'], v['key'], v['digest']],
          );
        }
      });
    }
    for (final owner in owners) {
      await db.customStatement('UPDATE member_mount_owners SET synced_config_rev=? WHERE scope=? AND local_id=?', [
        owner.data['config_rev'],
        scope,
        owner.data['local_id'],
      ]);
    }
    final sourcesUploaded = await _pushSourceEdits();
    if (pending.isNotEmpty || sourcesUploaded) await _pull();
    if (refreshConfig) await _pullConfig();
    await _project(reconcileConfig: refreshConfig);
    await _syncDocuments();
    await _projectMediaLinks();
  }

  /// Publishes the token-bearing authorization for server connections that are
  /// already bookmarked in this account but have never published one.
  ///
  /// [ConnectionRegistry.upsert] writes this record when a connection is added
  /// or re-authenticated, but a connection that predates the signed-in session
  /// (or was bookmarked through an older client) has never had one.
  ///
  /// Only connections with a non-tombstone bookmark in [scope] are eligible —
  /// the device-wide `connections` table has no account dimension, so publishing
  /// all of it would upload one account's server token into another account
  /// that later signs in on the same machine. A record this account already
  /// holds (alive or deleted) is left alone: re-publishing a deleted one would
  /// resurrect it, and overwriting a live one would replace a newer token from
  /// another device with this device's older one.
  Future<void> _publishAuthorizations() async {
    final sources = MemberSourceStore(db);
    final bookmarks = await sources.list(scope, 'connection');
    if (bookmarks.isEmpty) return;
    final bookmarked = {
      for (final bookmark in bookmarks)
        if (bookmark['id'] case final String id) id,
    };
    if (bookmarked.isEmpty) return;
    final rows = await db.select(db.connections).get();
    if (rows.isEmpty) return;
    for (final row in rows) {
      if (row.kind != 'jellyfin' && row.kind != 'emby') continue;
      if (!bookmarked.contains(row.id)) continue;
      _check();
      try {
        final known = await _rows('SELECT body FROM member_sync_records WHERE scope=? AND kind=? AND k=?', [
          scope,
          'authorization',
          _hash(['authorization', row.id]),
        ]);
        if (known.isNotEmpty) continue;
        final local = await _rows('SELECT body FROM member_source_configs WHERE scope=? AND kind=? AND id=?', [
          scope,
          'authorization',
          row.id,
        ]);
        if (local.isNotEmpty) continue;
        final json = jsonDecode(row.configJson) as Map<String, dynamic>;
        final revealed = await CredentialVault.revealConnectionConfig(row.kind, json);
        final connection = JellyfinConnection.fromConfigJson(
          id: row.id,
          json: revealed.config,
          createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
          dialect: row.kind == 'emby' ? MediaBrowserDialect.emby : MediaBrowserDialect.jellyfin,
        );
        if (connection.accessToken.isEmpty) {
          appLogger.w('Skipping authorization publish for ${row.id}: credential is locked on this device');
          continue;
        }
        await sources.putAuthorization(connection);
      } catch (error, stackTrace) {
        appLogger.w('Could not publish server authorization ${row.id}', error: error, stackTrace: stackTrace);
      }
    }
  }

  Future<void> _pullConfig() async {
    var cursor = 0;
    while (true) {
      _check();
      final response = await api.getJson(endpoint, query: {'after': '$cursor', 'scope': 'config'});
      final supportsConfigScope = response['scope'] == 'config';
      final page = response['items'] as List;
      if (page.isEmpty) break;
      _check();
      await db.transaction(() async {
        for (final r in page.cast<Map<String, dynamic>>()) {
          final rev = r['revision'] as int;
          if (rev <= cursor) throw const FormatException('Invalid library config cursor');
          cursor = rev;
          final kind = r['kind'] as String?;
          if (kind == null || kind == 'media') continue;
          await db.customStatement(
            '''INSERT INTO member_sync_records(scope,kind,k,rev,body,local_digest,dirty)
               VALUES(?,?,?,?,?,?,1)
               ON CONFLICT(scope,kind,k) DO UPDATE SET
                 rev=excluded.rev,
                 body=excluded.body,
                 local_digest=COALESCE(member_sync_records.local_digest,excluded.local_digest),
                 dirty=CASE
                   WHEN member_sync_records.dirty=1
                     OR member_sync_records.rev!=excluded.rev
                     OR member_sync_records.body IS NOT excluded.body
                   THEN 1
                   ELSE 0
                 END
               WHERE excluded.rev >= member_sync_records.rev''',
            [scope, kind, r['key'], rev, r['deleted'] == true ? null : r['ciphertext'], r['digest']],
          );
        }
      });
      if (!supportsConfigScope || (response['more'] != true && page.length < 100)) break;
    }
  }

  Future<bool> _pull() async {
    var cursor =
        (await _rows('SELECT rev FROM member_sync_cursor WHERE scope=?', [scope])).firstOrNull?.read<int>('rev') ?? 0;
    final initialCursor = cursor;
    bool? hasScans;
    while (true) {
      _check();
      final response = await api.getJson(endpoint, query: {'after': '$cursor'});
      final page = response['items'] as List;
      if (page.isEmpty) break;
      _check();
      await db.transaction(() async {
        for (final r in page.cast<Map<String, dynamic>>()) {
          final rev = r['revision'] as int;
          if (rev <= cursor) throw const FormatException('Invalid library cursor');
          cursor = rev;
          if (r['kind'] == 'media') {
            if (r['deleted'] != true) {
              final key = r['key'] as String;
              final _MediaDocument media;
              try {
                final doc = await _decryptDocument(r['ciphertext'] as String, 'media', key, compressed: true);
                media = _MediaDocument.decode(doc);
                if (_hash(['media', media.id]) != key) {
                  throw const FormatException('Invalid media identity');
                }
              } catch (error, stackTrace) {
                // A record from another namespace or with another key cannot be
                // applied; skipping it keeps the rest of the account usable.
                _logSkip('media', key, error, stackTrace);
                continue;
              }
              hasScans ??= (await _rows('SELECT 1 FROM member_media_observed WHERE scope=? LIMIT 1', [
                scope,
              ])).isNotEmpty;
              await _installDocument(media, rev, localScans: hasScans!);
            }
            continue;
          }
          await db.customStatement(
            'INSERT INTO member_sync_records(scope,kind,k,rev,body,local_digest,dirty) VALUES(?,?,?,?,?,?,1) ON CONFLICT(scope,kind,k) DO UPDATE SET rev=excluded.rev,body=excluded.body,local_digest=COALESCE(member_sync_records.local_digest,excluded.local_digest),dirty=1',
            [scope, r['kind'], r['key'], rev, r['deleted'] == true ? null : r['ciphertext'], r['digest']],
          );
        }
        await db.customStatement('INSERT OR REPLACE INTO member_sync_cursor VALUES(?,?)', [scope, cursor]);
      });
      if (response['more'] != true && page.length < 100) break;
    }
    if (cursor != initialCursor) db.markTablesUpdated([db.libraryItems]);
    return cursor != initialCursor;
  }

  Future<bool> _pushSourceEdits() async {
    // Snapshot the pending operations. An edit made during a request retains
    // its own op and will be sent against the revision received on this pull.
    final edits = await _rows('SELECT * FROM member_source_configs WHERE scope=? AND op IS NOT NULL', [scope]);
    for (var start = 0; start < edits.length; start += 32) {
      _check();
      final page = edits.skip(start).take(32).toList();
      final items = <Map<String, dynamic>>[];
      for (final row in page) {
        final kind = row.read<String>('kind'), id = row.read<String>('id');
        final k = _hash([kind, id]);
        final sealed = row.readNullable<String>('body');
        final clear = sealed == null ? null : await CredentialVault.reveal(sealed);
        if (sealed != null && clear == null) throw StateError('媒体源配置无法解锁');
        final payload = clear == null ? null : jsonDecode(clear) as Map<String, dynamic>;
        final observed = row.read<int>('revision');
        items.add({
          'kind': kind,
          'key': k,
          'revision': observed,
          'digest': _hash([kind, id, payload]),
          if (payload == null)
            'deleted': true
          else
            'ciphertext': await CloudKeyring.encryptCredentialJson(
              masterKey: key,
              payload: payload,
              aad: _aad(kind, k),
            ),
        });
      }
      final response = await api.postJson(endpoint, body: {'items': items});
      final receipts = response['acks'] as List;
      if (receipts.length != page.length) throw const FormatException('Incomplete source acknowledgement');
      _check();
      await db.transaction(() async {
        for (var i = 0; i < page.length; i++) {
          final row = page[i], receipt = receipts[i];
          if (receipt is! Map || receipt['applied'] is! bool || receipt['revision'] is! int) {
            throw const FormatException('Invalid source acknowledgement');
          }
          // Rejected (stale revision): keep the edit pending and adopt the
          // server's revision as the new base, so the next cycle rebases and
          // retries instead of silently dropping what the user changed.
          final applied = receipt['applied'] as bool;
          await db.customStatement(
            '''UPDATE member_source_configs SET server_key=?, revision=?,
            op=CASE WHEN ? AND op=? THEN NULL ELSE op END
            WHERE scope=? AND kind=? AND id=?''',
            [
              items[i]['key'],
              receipt['revision'] as int,
              applied ? 1 : 0,
              row.data['op'],
              scope,
              row.data['kind'],
              row.data['id'],
            ],
          );
          if (applied) {
            await db.customStatement('UPDATE member_sync_records SET dirty=1 WHERE scope=? AND kind=? AND k=?', [
              scope,
              row.data['kind'],
              items[i]['key'],
            ]);
          }
        }
      });
    }
    return edits.isNotEmpty;
  }

  Future<bool> _projectSources({bool reconcileAll = false}) async {
    var mutated = false;
    await db.transaction(() async {
      final rows = await _rows(
        reconcileAll
            ? "SELECT * FROM member_sync_records WHERE scope=? AND kind IN ('connection','iptv','authorization')"
            : "SELECT * FROM member_sync_records WHERE scope=? AND kind IN ('connection','iptv','authorization') AND dirty=1",
        [scope],
      );
      for (final row in rows) {
        _check();
        final kind = row.read<String>('kind'), k = row.read<String>('k'), rev = row.read<int>('rev');
        final isDirty = row.read<int>('dirty') == 1;
        if (row.data['body'] == null) {
          final existing = (await _rows(
            'SELECT body,op,revision FROM member_source_configs WHERE scope=? AND kind=? AND server_key=?',
            [scope, kind, k],
          )).firstOrNull;
          if (existing != null) {
            final existingRev = existing.read<int>('revision');
            final existingBody = existing.readNullable<String>('body');
            final existingOp = existing.readNullable<String>('op');
            if (existingRev != rev || (existingOp == null && existingBody != null)) {
              await db.customStatement(
                '''UPDATE member_source_configs SET revision=?,
                body=CASE WHEN op IS NULL THEN NULL ELSE body END WHERE scope=? AND kind=? AND server_key=?''',
                [rev, scope, kind, k],
              );
              if (existingOp == null && existingBody != null) mutated = true;
            }
          }
        } else {
          final Map<String, dynamic> payload;
          final String id;
          try {
            payload = await _open(row);
            id = payload['id'] as String;
            if (_hash([kind, id]) != k) throw const FormatException('Invalid source identity');
          } catch (error, stackTrace) {
            // One corrupt or foreign record must not wedge every later sync:
            // keep it dirty (so a fixed key can still apply) and move on.
            _logSkip(kind, k, error, stackTrace);
            continue;
          }
          final existing = (await _rows(
            'SELECT body,op,server_key,revision FROM member_source_configs WHERE scope=? AND kind=? AND id=?',
            [scope, kind, id],
          )).firstOrNull;
          final clearJson = jsonEncode(payload);
          var alreadyUpToDate = false;
          if (existing != null &&
              existing.read<int>('revision') == rev &&
              existing.readNullable<String>('server_key') == k) {
            if (existing.readNullable<String>('op') != null) {
              alreadyUpToDate = true;
            } else {
              final existingSealed = existing.readNullable<String>('body');
              if (existingSealed != null && await CredentialVault.reveal(existingSealed) == clearJson) {
                alreadyUpToDate = true;
              }
            }
          }
          if (!alreadyUpToDate) {
            final body = await CredentialVault.protect(clearJson);
            await db.customStatement(
              '''INSERT INTO member_source_configs(scope,kind,id,body,server_key,revision)
              VALUES(?,?,?,?,?,?) ON CONFLICT(scope,kind,id) DO UPDATE SET revision=excluded.revision,
              server_key=excluded.server_key,body=CASE WHEN op IS NULL THEN excluded.body ELSE member_source_configs.body END''',
              [scope, kind, id, body, k, rev],
            );
            if (existing == null || existing.readNullable<String>('op') == null) {
              mutated = true;
            }
          }
        }
        if (isDirty) {
          await db.customStatement('UPDATE member_sync_records SET dirty=0 WHERE scope=? AND kind=? AND k=?', [
            scope,
            kind,
            k,
          ]);
        }
      }
      if (mutated) MemberSourceStore(db).notify();
    });
    return mutated;
  }

  Future<Map<String, dynamic>> _open(QueryRow row) =>
      _decryptDocument(row.read<String>('body'), row.read<String>('kind'), row.read<String>('k'));
  Future<void> _project({bool reconcileConfig = false}) async {
    final dirty = await _rows('SELECT kind FROM member_sync_records WHERE scope=? AND dirty=1 GROUP BY kind', [scope]);
    final missingMountProjection = (await _rows(
      """SELECT 1 FROM member_sync_records r
         WHERE r.scope=? AND r.kind='range' AND r.body IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM mounts m WHERE m.id = 'member:' || r.k)
           AND NOT EXISTS (
             SELECT 1 FROM member_mount_owners o JOIN mounts m ON m.id=o.local_id
             WHERE o.scope=? AND o.range_key=r.k AND m.kind='local'
           )
         LIMIT 1""",
      [scope, scope],
    )).isNotEmpty;
    if (dirty.isEmpty && !reconcileConfig && !missingMountProjection) return;
    _check();
    final kinds = dirty.map((r) => r.read<String>('kind')).toSet();
    var mutated = false;
    if (reconcileConfig || kinds.contains('iptv') || kinds.contains('connection') || kinds.contains('authorization')) {
      mutated |= await _projectSources(reconcileAll: reconcileConfig);
    }
    if (reconcileConfig ||
        missingMountProjection ||
        kinds.any((k) => k == 'mount' || k == 'range' || k == 'folder' || k == 'credential')) {
      final rows = await _rows(
        "SELECT * FROM member_sync_records WHERE scope=? AND kind IN ('mount','range','folder','credential')",
        [scope],
      );
      final skippedRecords = <String>{};
      final byType = <String, Map<String, Map<String, dynamic>>>{};
      for (final row in rows) {
        if (row.data['body'] == null) continue;
        final kind = row.read<String>('kind'), k = row.read<String>('k');
        try {
          (byType[kind] ??= {})[k] = await _open(row);
        } catch (error, stackTrace) {
          // Foreign or corrupt record: leave it dirty for a later attempt and
          // keep projecting everything else.
          skippedRecords.add('$kind:$k');
          _logSkip(kind, k, error, stackTrace);
        }
      }
      final activeRanges = {
        for (final entry in (byType['range'] ?? {}).entries)
          if (byType['mount']?.containsKey(entry.value['source']) == true) 'member:${entry.key}',
      };
      final existingMounts = await _rows("SELECT id FROM mounts WHERE id GLOB 'member:*'");
      // A record from another namespace cannot vouch for the mounts this
      // account still owns, so keep them rather than deleting what we could
      // not read.
      final unreadableMounts = skippedRecords.any((s) => s.startsWith('mount:') || s.startsWith('range:'));
      if (!unreadableMounts) {
        for (final previous in existingMounts) {
          final id = previous.read<String>('id');
          if (!activeRanges.contains(id)) {
            await mounts.dropCachedDriver(id);
            await mounts.registry.remove(id);
            mutated = true;
          }
        }
      }
      final owned = {
        for (final r in await _rows(
          "SELECT range_key,local_id FROM member_mount_owners WHERE scope=? AND local_id NOT GLOB 'member:*'",
          [scope],
        ))
          r.data['range_key']: r.read<String>('local_id'),
      };
      for (final mountEntry in (byType['mount'] ?? {}).entries) {
        if (StorageKind.fromId(mountEntry.value['kind'] as String) == null) {
          skippedRecords.add('mount:${mountEntry.key}');
        }
      }
      for (final e in (byType['range'] ?? {}).entries) {
        final range = e.value, sourceKey = range['source'] as String?, source = byType['mount']?[sourceKey];
        if (source == null) continue;
        final kind = StorageKind.fromId(source['kind'] as String);
        if (kind == null) {
          if (sourceKey != null) skippedRecords.add('mount:$sourceKey');
          skippedRecords.add('range:${e.key}');
          skippedRecords.add('credential:${e.key}');
          for (final folderEntry in (byType['folder'] ?? {}).entries) {
            if (folderEntry.value['range'] == e.key) {
              skippedRecords.add('folder:${folderEntry.key}');
            }
          }
          continue;
        }
        final credential = byType['credential']?[e.key];
        final id = 'member:${e.key}';
        final existing = await mounts.registry.get(id);
        final original = owned[e.key] == null ? null : await mounts.registry.get(owned[e.key]!);
        // Keep the original mounted source independent. On this device the
        // account mirror only supplies versions absent from the local index.
        if (original != null && kind == StorageKind.local) continue;
        if (original != null) {
          if (original.hasPortableCredentials &&
              credential != null &&
              !_equality.equals(original.portableCredentials(), credential)) {
            final sealed = await CredentialVault.protect(jsonEncode(credential));
            await db.customStatement(
              'INSERT INTO member_portable_credentials(scope,range_key,body) VALUES(?,?,?) ON CONFLICT(scope,range_key) DO UPDATE SET body=excluded.body WHERE member_portable_credentials.op IS NULL',
              [scope, e.key, sealed],
            );
            await mounts.dropCachedDriver(original.id);
            mutated = true;
          }
        }
        final folders = byType['folder']?.values.where((f) => f['range'] == e.key).toList() ?? [];
        final includes = {for (final f in folders) ...(f['includes'] as List).cast<String>()};
        final excludes = folders.isEmpty
            ? <String>{}
            : folders.map((f) => (f['excludes'] as List).cast<String>().toSet()).reduce((a, b) => a.intersection(b));
        final config = <String, Object?>{
          'accountSourceKey': range['source'],
          'reportedFolderSelection': ?existing?.config['reportedFolderSelection'],
          if (original != null) 'originalMountId': original.id,
          if (kind == StorageKind.local) 'originDevice': ?source['origin_device'],
          if (kind == StorageKind.local) MountKeys.rootPath: ?existing?.config[MountKeys.rootPath],
          if (kind == StorageKind.quark) 'linkedQuarkUid': ?source['account_uid'],
          ...Map<String, dynamic>.from(range['config'] as Map),
          if (includes.isNotEmpty && !includes.contains('/')) MountKeys.includePaths: includes.toList()..sort(),
          if (excludes.isNotEmpty) MountKeys.excludePaths: excludes.toList()..sort(),
          ...?(credential?['config'] as Map?)?.cast<String, Object?>(),
        };
        if (original != null) {
          // Show the account union but report only the directories selected here.
          final merged = original.copyWith(
            displayName: source['name'] as String,
            config: {
              for (final entry in original.config.entries)
                if (entry.key != MountKeys.includePaths &&
                    entry.key != MountKeys.excludePaths &&
                    entry.key != 'reportedFolderSelection')
                  entry.key: entry.value,
              'reportedDisplayName': original.config['reportedDisplayName'] ?? original.displayName,
              'reportedFolderSelection': original.config['reportedFolderSelection'] ?? original.folderSelection,
              MountKeys.includePaths: ?config[MountKeys.includePaths],
              MountKeys.excludePaths: ?config[MountKeys.excludePaths],
            },
          );
          if (original.displayName != merged.displayName || !_equality.equals(original.config, merged.config)) {
            // Preserve the device-owned credential under the account overlay.
            await mounts.registry.updateScanFolders(original.id, merged);
            mutated = true;
          }
        }
        // A device may have independently authorized this cloud drive.
        final deviceBound = kind == StorageKind.quark || kind == StorageKind.local;
        final secrets = credential == null
            ? (deviceBound ? original?.secrets ?? existing?.secrets ?? <String, String>{} : <String, String>{})
            : Map<String, String>.from(credential['secrets'] as Map);
        if (existing == null ||
            existing.displayName != source['name'] ||
            !_equality.equals(existing.config, config) ||
            !_equality.equals(existing.secrets, secrets)) {
          await mounts.dropCachedDriver(id);
          await mounts.registry.upsert(
            StorageMount(id: id, kind: kind, displayName: source['name'] as String, config: config, secrets: secrets),
          );
          mutated = true;
        }
        // A downloaded file can be matched manually before this device scans the mount.
        await db.customStatement(
          'INSERT OR IGNORE INTO member_mount_owners(local_id,scope,source_key,range_key,synced_config_rev) VALUES(?,?,?,?,0)',
          [id, scope, range['source'], e.key],
        );
      }
      if (skippedRecords.isEmpty) {
        await db.customStatement(
          "UPDATE member_sync_records SET dirty=0 WHERE scope=? AND kind IN ('mount','range','folder','credential')",
          [scope],
        );
      } else {
        for (final row in rows) {
          if (row.read<int>('dirty') != 1) continue;
          final rKind = row.read<String>('kind'), rKey = row.read<String>('k');
          if (skippedRecords.contains('$rKind:$rKey')) continue;
          await db.customStatement('UPDATE member_sync_records SET dirty=0 WHERE scope=? AND kind=? AND k=?', [
            scope,
            rKind,
            rKey,
          ]);
        }
      }
    }
    if (!mutated) return;
    changed = true;
    db.markTablesUpdated([db.libraryItems, db.libraryFiles, db.mounts]);
  }
}
