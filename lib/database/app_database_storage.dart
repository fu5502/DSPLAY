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
  Future<void> _attachScanStore({required bool create}) async {
    await customStatement('PRAGMA busy_timeout = 10000');
    final main = (await customSelect(
      'PRAGMA database_list',
    ).get()).singleWhere((r) => r.read<String>('name') == 'main');
    final file = main.read<String>('file');
    final scan = file.isEmpty ? null : _scanFileFor(File(file));
    if (!create && scan != null && !await scan.exists()) {
      throw StateError('缺少扫描数据库，请从同一次备份恢复作品库和扫描库。');
    }
    await customStatement('ATTACH DATABASE ? AS scan', [scan?.path ?? ':memory:']);

    // With a rollback journal on each on-disk file SQLite can commit both
    // through its super-journal, including when the process loses power.
    for (final schema in ['main', 'scan']) {
      final mode = (await customSelect('PRAGMA $schema.journal_mode').getSingle()).read<String>('journal_mode');
      if (scan != null && mode != 'delete') {
        throw StateError('数据库 $schema 的日志模式为 $mode，需要 DELETE 以保证双库事务。');
      }
      await customStatement('PRAGMA $schema.synchronous = FULL');
    }
  }

  Future<void> _verifyStorePair() async {
    final version = (await customSelect('PRAGMA scan.user_version').getSingle()).read<int>('user_version');
    if (version != schemaVersion) {
      throw StateError('扫描数据库版本为 $version，作品库需要 $schemaVersion，请恢复同一对数据库。');
    }
    final match = await customSelect('''
      SELECT 1 FROM main.store_pair m JOIN scan.store_pair s ON s.id=m.id
      WHERE m.singleton=1 AND s.singleton=1
    ''').getSingleOrNull();
    if (match == null) throw StateError('作品库与扫描库来自不同资料，请恢复同一对数据库。');
  }

  Future<void> _beginImmediateWithRetry({Duration timeout = const Duration(seconds: 10)}) async {
    final deadline = Stopwatch()..start();
    var delayMs = 10;
    while (true) {
      try {
        await customStatement('BEGIN IMMEDIATE');
        return;
      } on SqliteException catch (e) {
        final isBusy = e.resultCode == 5 || e.resultCode == 6;
        if (!isBusy || deadline.elapsed >= timeout) rethrow;
        await Future<void>.delayed(Duration(milliseconds: delayMs));
        if (delayMs < 100) delayMs = delayMs * 2 > 100 ? 100 : delayMs * 2;
      }
    }
  }

  Future<void> _createStores(Migrator migrator) async {
    await _attachScanStore(create: true);
    await _beginImmediateWithRetry();
    try {
      // Another opener may have finished while this connection waited for the
      // SQLite write lock. Never initialize half of an existing pair.
      final version = (await customSelect('PRAGMA main.user_version').getSingle()).read<int>('user_version');
      if (version == schemaVersion) {
        await _verifyStorePair();
        await customStatement('COMMIT');
        return;
      }
      final occupied = await customSelect('''
        SELECT 1 FROM main.sqlite_schema WHERE name NOT GLOB 'sqlite_*'
        UNION ALL SELECT 1 FROM scan.sqlite_schema WHERE name NOT GLOB 'sqlite_*' LIMIT 1
      ''').getSingleOrNull();
      final scanVersion = (await customSelect('PRAGMA scan.user_version').getSingle()).read<int>('user_version');
      if (version != 0 || scanVersion != 0 || occupied != null) {
        throw StateError('目录中存在未配对的数据库，请恢复同一次备份。');
      }
      for (final entity in allSchemaEntities) {
        if (identical(entity, libraryFiles) || identical(entity, libraryScanStates)) {
          await _createScanTable(entity as TableInfo);
        } else if (entity is Index && entity.entityName.startsWith('idx_library_files_')) {
          final sql = entity.createStatementsByDialect[SqlDialect.sqlite]!;
          await customStatement(sql.replaceFirst(entity.entityName, 'scan.${entity.entityName}'));
        } else {
          await migrator.create(entity);
        }
      }
      await LibraryAccountState.createSchema(this);
      await _ensureSyncJournalSchema();
      await _ensureWorkspaceArchiveSchema();
      for (final schema in ['main', 'scan']) {
        await customStatement(
          'CREATE TABLE $schema.store_pair (singleton INTEGER PRIMARY KEY CHECK(singleton=1), id TEXT NOT NULL)',
        );
        await customStatement('PRAGMA $schema.user_version = $schemaVersion');
      }
      await customStatement('INSERT INTO main.store_pair VALUES (1,lower(hex(randomblob(16))))');
      await customStatement('INSERT INTO scan.store_pair SELECT * FROM main.store_pair');
      await customStatement('COMMIT');
    } catch (_) {
      try {
        await customStatement('ROLLBACK');
      } catch (_) {
        // Ignore rollback error if BEGIN IMMEDIATE did not start a transaction.
      }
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
