part of 'app_database.dart';

const _libraryDatabaseName = 'ttplay_library.db';

File _scanFileFor(File library) {
  final name = p.basename(library.path);
  final companion = name == _libraryDatabaseName
      ? 'ttplay_scan.db'
      : '${p.basenameWithoutExtension(name)}.scan${p.extension(name)}';
  return File(p.join(library.parent.path, companion));
}

extension _DatabaseStorage on AppDatabase {
  int? _sqliteCode(Object error) {
    final cause = error is DriftRemoteException ? error.remoteCause : error;
    return cause is SqliteException ? cause.resultCode & 0xff : null;
  }

  Future<int> _version(String schema) async =>
      (await customSelect('PRAGMA $schema.user_version').getSingle()).read<int>('user_version');

  Future<bool> _emptyCache() async =>
      (await customSelect(
        "SELECT 1 FROM scan.sqlite_schema WHERE name NOT GLOB 'sqlite_*' LIMIT 1",
      ).getSingleOrNull()) ==
      null;

  Future<bool> _sameOwner() async {
    final hasOwner = await customSelect("SELECT 1 FROM scan.sqlite_schema WHERE name='store_pair'").getSingleOrNull();
    if (hasOwner == null) return false;
    return await customSelect(
          'SELECT 1 FROM main.store_pair m JOIN scan.store_pair s ON s.id=m.id WHERE m.singleton=1 AND s.singleton=1',
        ).getSingleOrNull() !=
        null;
  }

  Future<void> _attachScanStore() async {
    await customStatement('PRAGMA busy_timeout = 10000');
    final main = (await customSelect(
      'PRAGMA database_list',
    ).get()).singleWhere((r) => r.read<String>('name') == 'main');
    final path = main.read<String>('file');
    final scan = path.isEmpty ? null : _scanFileFor(File(path));
    final version = await _version('main');
    var usePrivateCache = false;
    try {
      await customStatement('ATTACH DATABASE ? AS scan', [scan?.path ?? ':memory:']);
      if (scan != null && version != 0 && !await _emptyCache()) {
        final scanVersion = await _version('scan');
        usePrivateCache =
            !await _sameOwner() ||
            (version == 48 && scanVersion != 48) ||
            ![48, _cacheVersion].contains(scanVersion) ||
            (await customSelect('PRAGMA scan.journal_mode').getSingle()).read<String>('journal_mode') != 'delete';
      }
    } catch (e) {
      // A damaged/unopenable cache must not prevent recovery of a healthy main.
      if (scan == null || version == 0 || ![8, 11, 14, 26].contains(_sqliteCode(e))) rethrow;
      usePrivateCache = true;
    }
    if (usePrivateCache) {
      final owner = (await customSelect(
        'SELECT id FROM main.store_pair WHERE singleton=1',
      ).getSingle()).read<String>('id');
      if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(owner)) throw StateError('作品库标识无效。');
      if ((await customSelect('PRAGMA database_list').get()).any((r) => r.data['name'] == 'scan')) {
        await customStatement('DETACH DATABASE scan');
      }
      await customStatement('ATTACH DATABASE ? AS scan', ['${scan!.path}.$owner']);
    }
    for (final schema in ['main', 'scan']) {
      final mode = (await customSelect('PRAGMA $schema.journal_mode').getSingle()).read<String>('journal_mode');
      if (scan != null && mode != 'delete') {
        throw StateError('数据库 $schema 的日志模式为 $mode，需要 DELETE 以保证双库事务。');
      }
      await customStatement('PRAGMA $schema.synchronous = FULL');
    }
  }

  Future<void> _beginImmediateWithRetry({Duration timeout = const Duration(seconds: 10)}) async {
    final deadline = Stopwatch()..start();
    var delayMs = 10;
    while (true) {
      try {
        await customStatement('BEGIN IMMEDIATE');
        return;
      } catch (e) {
        final isBusy = [5, 6].contains(_sqliteCode(e));
        if (!isBusy || deadline.elapsed >= timeout) rethrow;
        await Future<void>.delayed(Duration(milliseconds: delayMs));
        if (delayMs < 100) delayMs = delayMs * 2 > 100 ? 100 : delayMs * 2;
      }
    }
  }

  static const _cacheVersion = 1;
  static const _ownerTable = '(singleton INTEGER PRIMARY KEY CHECK(singleton=1), id TEXT NOT NULL)';

  Future<bool> _cacheIsCurrent() async {
    if (await _version('scan') != _cacheVersion || !await _sameOwner()) return false;
    return await customSelect(
          'SELECT 1 FROM main.library_cache_state m JOIN scan.scan_cache_stamp s ON s.stamp=m.stamp',
        ).getSingleOrNull() !=
        null;
  }

  Future<void> _openStores(Migrator migrator) async {
    await _attachScanStore();
    // Check and initialize under the same lock, including on concurrent first opens.
    await _beginImmediateWithRetry();
    try {
      final version = await _version('main');
      if (version == 0) {
        final occupied = await customSelect(
          "SELECT 1 FROM main.sqlite_schema WHERE name NOT GLOB 'sqlite_*' LIMIT 1",
        ).getSingleOrNull();
        if (occupied != null || !await _emptyCache()) throw StateError('目录中存在未配对的数据库，请从备份恢复。');
        for (final entity in allSchemaEntities.where((e) => !_scanEntity(e))) {
          await migrator.create(entity);
        }
        await LibraryAccountState.createSchema(this);
        await _ensureSyncJournalSchema();
        await _ensureWorkspaceArchiveSchema();
        await customStatement('CREATE TABLE main.store_pair $_ownerTable');
        await customStatement('INSERT INTO main.store_pair VALUES (1,lower(hex(randomblob(16))))');
        await _createCacheState();
        await _createCache();
      } else if (version == 48) {
        final empty = await _emptyCache();
        if (!empty && (await _version('scan') != 48 || !await _sameOwner())) {
          throw StateError('旧扫描库与作品库不匹配。');
        }
        await _backupStores('v48', includeScan: !empty);
        await createSourceBindingSchema(this);
        await _createCacheState();
        if (empty) {
          await _recoverDocumentBindings();
          await _createCache();
        } else {
          for (final table in ['member_media_links', 'member_media_observed']) {
            await customStatement('INSERT INTO main.$table SELECT * FROM scan.$table');
            await customStatement('DROP TABLE scan.$table');
          }
          await customStatement(
            """INSERT INTO library_source_bindings SELECT id,mount_id,path,remote_id,item_id,match_locked
            FROM scan.library_files WHERE role='video' AND match_state='matched' AND item_id IS NOT NULL""",
          );
          await customStatement("""UPDATE library_cache_state SET high_water=COALESCE(
            (SELECT seq FROM scan.sqlite_sequence WHERE name='library_files'),0)""");
          await _stampNewCache();
        }
      } else if (version == schemaVersion) {
        if (!await _cacheIsCurrent()) {
          if (!await _emptyCache()) {
            final oldVersion = await _version('scan');
            if (![_cacheVersion, 48].contains(oldVersion) || !await _sameOwner()) throw StateError('无法识别此扫描库。');
            await _backupStores('stale-scan', includeScan: true);
            for (final table in [
              'library_files',
              'library_scan_states',
              'store_pair',
              if (oldVersion == 48) ...['member_media_links', 'member_media_observed'] else 'scan_cache_stamp',
            ]) {
              await customStatement('DROP TABLE scan.$table');
            }
          }
          await _createCache();
        }
      } else {
        throw StateError('不支持的作品库版本 v$version。');
      }
      if (version != schemaVersion) await customStatement('PRAGMA main.user_version = $schemaVersion');
      await customStatement('COMMIT');
    } catch (_) {
      await customStatement('ROLLBACK');
      rethrow;
    }
  }

  bool _scanEntity(DatabaseSchemaEntity entity) =>
      identical(entity, libraryFiles) ||
      identical(entity, libraryScanStates) ||
      (entity is Index && entity.entityName.startsWith('idx_library_files_'));

  Future<void> _createCacheState() async {
    await customStatement(
      'CREATE TABLE main.library_cache_state(singleton INTEGER PRIMARY KEY CHECK(singleton=1), stamp BLOB NOT NULL, high_water INTEGER NOT NULL)',
    );
    await customStatement('INSERT INTO library_cache_state VALUES(1,randomblob(16),0)');
  }

  Future<void> _createCache() async {
    for (final entity in allSchemaEntities.where(_scanEntity)) {
      if (entity is TableInfo) {
        await _createScanTable(entity);
      } else if (entity is Index) {
        final sql = entity.createStatementsByDialect[SqlDialect.sqlite]!;
        await customStatement(sql.replaceFirst(entity.entityName, 'scan.${entity.entityName}'));
      }
    }
    await customStatement('CREATE TABLE scan.store_pair $_ownerTable');
    await customStatement('INSERT INTO scan.store_pair SELECT * FROM main.store_pair');
    await customStatement(
      "INSERT INTO scan.sqlite_sequence(name,seq) SELECT 'library_files',high_water FROM library_cache_state",
    );
    await _stampNewCache();
  }

  Future<void> _stampNewCache() async {
    await customStatement('CREATE TABLE scan.scan_cache_stamp(stamp BLOB NOT NULL)');
    await customStatement('INSERT INTO scan.scan_cache_stamp SELECT stamp FROM library_cache_state');
    await customStatement('PRAGMA scan.user_version = $_cacheVersion');
  }

  // v48 local edits carry a physical handle. Acknowledged documents instead
  // identify their source by account/range and (for Quark) the remote fid.
  Future<void> _recoverDocumentBindings() async {
    String sources(String body) =>
        """
      SELECT d.scope,d.media_id,d.server_revision,d.media_id AS leaf,s.key AS fid,s.value AS src,NULL AS sn,NULL AS ep
        FROM library_items d,json_each(d.$body,'\$.sources') s
      UNION ALL
      SELECT d.scope,d.media_id,d.server_revision,d.media_id||':s'||s.key||':e'||e.key,f.key,f.value,
        CAST(s.key AS INTEGER),CAST(e.key AS INTEGER) FROM library_items d,
        json_each(d.$body,'\$.seasons') s,json_each(s.value) e,json_each(e.value) f""";
    await customStatement('CREATE TEMP VIEW legacy_sources AS ${sources('document')}');
    await customStatement(
      """INSERT OR IGNORE INTO library_source_bindings(file_id,mount_id,path,remote_id,item_id,locked)
      SELECT json_extract(src,'\$.local_id'),m.id,json_extract(src,'\$.path'),json_extract(src,'\$.remote'),i.id,
        COALESCE(json_extract(src,'\$.locked'),0)
      FROM legacy_sources JOIN library_catalog_entries i ON i.work_key=leaf JOIN mounts m ON m.id=json_extract(src,'\$.mount')
      WHERE json_type(src,'\$.local_id')='integer' AND json_type(src,'\$.path')='text'""",
    );
    await customStatement("""UPDATE library_cache_state SET high_water=max(
      COALESCE((SELECT max(file_id) FROM library_source_bindings),0),
      COALESCE((SELECT max(j.atom) FROM library_items d,json_tree(d.document) j
        WHERE j.key IN ('id','local_id') AND j.type='integer'),0),
      COALESCE((SELECT max(CAST(p.key AS INTEGER)) FROM library_items d,json_each(d.pending) p),0),
      COALESCE((SELECT max(CAST(p.key AS INTEGER)) FROM library_items d,json_each(d.local_details) p),0))""");

    const mounts = """JOIN member_mount_owners o ON o.scope=v.scope AND o.range_key=json_extract(v.src,'\$.range')
      JOIN mounts m ON m.id=o.local_id AND m.kind<>'local' AND m.id NOT GLOB 'member:*' AND m.id NOT GLOB 'cloud:*'""";
    const sameFile = """b.file_id=CASE WHEN m.kind='quark' AND json_extract(v.src,'\$.remote') IS NOT NULL
      THEN (SELECT file_id FROM library_source_bindings WHERE mount_id=m.id AND remote_id=json_extract(v.src,'\$.remote') ORDER BY file_id DESC LIMIT 1)
      ELSE (SELECT file_id FROM library_source_bindings WHERE mount_id=m.id AND path=json_extract(v.src,'\$.path') ORDER BY file_id DESC LIMIT 1) END""";
    await customStatement("""INSERT INTO library_source_bindings(file_id,mount_id,path,remote_id,item_id,locked)
      SELECT (SELECT high_water FROM library_cache_state)+row_number() OVER (ORDER BY m.id,v.fid),
        m.id,json_extract(src,'\$.path'),json_extract(src,'\$.remote'),i.id,COALESCE(json_extract(src,'\$.locked'),0)
      FROM legacy_sources v $mounts JOIN library_catalog_entries i ON i.work_key=v.leaf
      WHERE json_type(src,'\$.path')='text' AND NOT EXISTS(SELECT 1 FROM library_source_bindings b WHERE $sameFile)""");
    await customStatement(
      'UPDATE library_cache_state SET high_water=max(high_water,COALESCE((SELECT max(file_id) FROM library_source_bindings),0))',
    );
    await customStatement('DROP VIEW legacy_sources');

    // Reconstruct the acknowledged baseline separately from offline edits.
    // The device's original path was never uploaded for local-disk mounts.
    await customStatement("""CREATE TEMP TABLE legacy_observations AS SELECT v.*,b.file_id,b.mount_id FROM
      (${sources('snapshot')}) v $mounts JOIN library_source_bindings b ON $sameFile""");
    await customStatement(
      """INSERT OR IGNORE INTO member_media_links(scope,fid,media_id,source,match_rev,needs_apply)
      SELECT scope,fid,media_id,json_patch(src,json_object('season',sn,'episode',ep)),server_revision,0 FROM legacy_observations""",
    );
    await customStatement("""INSERT OR IGNORE INTO member_media_observed(scope,local_file,fid,match_rev,facts,origin)
      SELECT scope,file_id,fid,server_revision,json_remove(src,'\$.locked','\$.season','\$.episode'),
        json_set(src,'\$.local_id',file_id,'\$.mount',mount_id) FROM legacy_observations""");
    await customStatement('DROP TABLE legacy_observations');
  }

  // BEGIN IMMEDIATE excludes writers to both rollback-journal databases.
  // No schema or data has been changed when these copies are taken.
  Future<void> _backupStores(String label, {required bool includeScan}) async {
    final files = await customSelect('PRAGMA database_list').get();
    final main = File(files.singleWhere((r) => r.data['name'] == 'main').read<String>('file'));
    if (main.path.isEmpty) return;
    final dir = await main.parent.createTemp('.partial-ttplay-backup-$label-');
    try {
      await main.copy(p.join(dir.path, p.basename(main.path)));
      if (includeScan) {
        final scan = File(files.singleWhere((r) => r.data['name'] == 'scan').read<String>('file'));
        await scan.copy(p.join(dir.path, p.basename(_scanFileFor(main).path)));
      }
      await dir.rename(p.join(main.parent.path, p.basename(dir.path).substring('.partial-'.length)));
    } catch (_) {
      await dir.delete(recursive: true);
      rethrow;
    }
  }

  // Drift supplies the same column definitions used by regular migrations.
  // Scope only the table name to scan; generated queries keep using the real
  // table so UPSERT, RETURNING and last_insert_rowid retain SQLite semantics.
  Future<void> _createScanTable(TableInfo table) async {
    final context = GenerationContext.fromDb(this, supportsVariables: false);
    final definitions = <String>[];
    for (final column in table.$columns) {
      column.writeColumnDefinition(context);
      definitions.add(context.sql);
      context.buffer.clear();
    }
    if (!table.$columns.any((c) => c.hasAutoIncrement) && table.$primaryKey.isNotEmpty) {
      definitions.add('PRIMARY KEY (${table.$primaryKey.map((c) => context.identifier(c.name)).join(', ')})');
    }
    await customStatement('CREATE TABLE scan.${context.identifier(table.actualTableName)} (${definitions.join(', ')})');
  }
}

/// Library maintenance that has to see the catalog, the scan cache and the
/// account's mount ownership together.
extension LibraryStoreMaintenance on AppDatabase {
  /// Drops media-document sources that point at mounts which no longer exist.
  ///
  /// Deleting a mount takes its scanned files, source bindings and scan state
  /// with it, but a media document keeps its own copy of each source in
  /// `overlay`, and the scanner's unacknowledged edit for those files in
  /// `pending`. Left behind, the library keeps listing a share that is gone —
  /// its documents still match the catalog's visibility rule.
  ///
  /// Drops those entries, marks the affected documents dirty so the account
  /// receives the removal through the same path a scan edit uses, and returns
  /// how many documents changed. A source owned by a member range is kept.
  Future<int> pruneOrphanLibrarySources() async {
    return transaction(() async {
      final orphanSources = await customSelect(
        '''SELECT d.id AS doc,j.fullkey AS path FROM library_items d,json_tree(d.document) j
          WHERE j.key='mount'
            AND j.value NOT IN (SELECT id FROM mounts)
            AND j.value NOT IN (SELECT local_id FROM member_mount_owners WHERE local_id IS NOT NULL)''',
      ).get();
      // A staged edit belongs to a local file row; without that row it can
      // only describe a source that no longer exists.
      final staleEdits = await customSelect(
        '''SELECT d.id AS doc,j.key AS key FROM library_items d,json_each(d.pending) j
          WHERE j.key GLOB '[0-9]*'
            AND CAST(j.key AS INTEGER) NOT IN (SELECT id FROM scan.library_files)''',
      ).get();
      if (orphanSources.isEmpty && staleEdits.isEmpty) return 0;

      final overwritten = <int, List<String>>{};
      final edits = <int, List<String>>{};
      for (final row in orphanSources) {
        final path = row.read<String>('path');
        // `$.sources."<fid>".mount` or `$.seasons."<n>"."<e>"."<fid>".mount`
        // names the source entry to remove: everything before `.mount`.
        if (!path.endsWith('.mount')) continue;
        overwritten.putIfAbsent(row.read<int>('doc'), () => []).add(path.substring(0, path.length - '.mount'.length));
      }
      for (final row in staleEdits) {
        edits.putIfAbsent(row.read<int>('doc'), () => []).add(row.read<String>('key'));
      }

      var changed = 0;
      for (final doc in {...overwritten.keys, ...edits.keys}) {
        final sets = <String>[];
        final variables = <Variable<Object>>[];
        final paths = overwritten[doc];
        if (paths != null) {
          // JSON null in the overlay shadows the entry out of the merged
          // document (json_patch treats it as a deletion).
          sets.add('overlay=json_set(overlay,${List.filled(paths.length, '?,NULL').join(',')})');
          variables.addAll(paths.map(Variable.withString));
        }
        final removed = edits[doc];
        if (removed != null) {
          sets.add('pending=json_remove(pending,${List.filled(removed.length, '?').join(',')})');
          variables.addAll(removed.map((key) => Variable.withString('\$."$key"')));
        }
        // The same dirty flag a scan stage sets: the account learns about the
        // removal on the next sync rather than keeping the source forever.
        sets.add('sync_mark=hex(randomblob(16))');
        await customUpdate(
          'UPDATE library_items SET ${sets.join(',')} WHERE id=?',
          variables: [...variables, Variable.withInt(doc)],
        );
        changed++;
      }
      return changed;
    });
  }
}
