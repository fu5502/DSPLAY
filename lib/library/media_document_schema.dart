import '../database/app_database.dart';

/// Editable movie/show documents and unacknowledged changes from the local scanner.
Future<void> createMediaSchema(AppDatabase db) async {
  for (final sql in const [
    '''CREATE TABLE IF NOT EXISTS library_items (
        id INTEGER PRIMARY KEY, scope TEXT NOT NULL, media_id TEXT NOT NULL, media_type TEXT GENERATED ALWAYS AS (CASE WHEN media_id GLOB '*:show:*' THEN 'show' ELSE 'movie' END) VIRTUAL,
        snapshot TEXT NOT NULL DEFAULT '{}', overlay TEXT NOT NULL DEFAULT '{}', local_details TEXT NOT NULL DEFAULT '{}',
        document TEXT GENERATED ALWAYS AS (CASE WHEN overlay='{}' THEN snapshot ELSE json_patch(snapshot,overlay) END) VIRTUAL,
        library_type TEXT GENERATED ALWAYS AS (COALESCE(json_extract(overlay,'\$.library_type'),json_extract(snapshot,'\$.library_type'),media_type)) VIRTUAL,
        episode_count INTEGER NOT NULL DEFAULT 0, source_count INTEGER NOT NULL DEFAULT 0, source_ids TEXT NOT NULL DEFAULT '[]',
        server_revision INTEGER NOT NULL DEFAULT 0, pending TEXT NOT NULL DEFAULT '{}',
        sync_mark TEXT, UNIQUE(scope,media_id))''',
    "CREATE INDEX IF NOT EXISTS idx_media_remote_keys ON library_items(scope) WHERE source_ids<>'[]'",
    'CREATE INDEX IF NOT EXISTS idx_media_type ON library_items(scope,media_type,media_id)',
    'CREATE INDEX IF NOT EXISTS idx_media_shelf ON library_items(scope,library_type,media_id)',
    'CREATE INDEX IF NOT EXISTS idx_media_pending ON library_items(scope,media_id) WHERE sync_mark IS NOT NULL',
    'CREATE INDEX IF NOT EXISTS idx_member_apply ON member_sync_records(scope,kind,k) WHERE dirty=1',
    '''CREATE TABLE IF NOT EXISTS member_media_links (
        scope TEXT NOT NULL, fid TEXT NOT NULL, media_id TEXT NOT NULL, source TEXT NOT NULL,
        match_rev INTEGER NOT NULL, needs_apply INTEGER NOT NULL DEFAULT 1, PRIMARY KEY(scope,fid))''',
    '''CREATE TABLE IF NOT EXISTS member_media_observed (
        scope TEXT NOT NULL, local_file INTEGER NOT NULL, fid TEXT NOT NULL,
        match_rev INTEGER NOT NULL, facts TEXT NOT NULL, origin TEXT, PRIMARY KEY(scope,local_file))''',
    'CREATE INDEX IF NOT EXISTS idx_media_observed_fid ON member_media_observed(scope,fid)',
    'CREATE INDEX IF NOT EXISTS idx_media_link_apply ON member_media_links(scope,media_id,fid) WHERE needs_apply=1',
    'CREATE TABLE IF NOT EXISTS member_media_projecting (singleton INTEGER PRIMARY KEY)',
    '''CREATE VIEW IF NOT EXISTS member_local_media_sources AS SELECT f.id AS local_file,i.id AS leaf,s.id AS show_id,
      CASE i.kind WHEN 'episode' THEN s.work_key ELSE i.work_key END AS media_id,COALESCE(s.library_type,i.library_type) AS shelf,
      COALESCE(o.scope,(SELECT scope FROM member_sync_active),'guest') AS scope,
      COALESCE(obs.fid,'local:'||f.id) AS fid, i.kind AS leaf_kind,
      COALESCE(i.season_number,1) AS sn, i.episode_number AS en,
      json_object('mount',f.mount_id,'path',f.path,'remote',f.remote_id,'size',f.size,
        'file_key',f.file_key,'version',f.version_label,'season',i.season_number,'episode',i.episode_number,
        'locked',MAX(f.match_locked,i.locked),'local_id',f.id,'duration',f.duration_ms,
        'width',f.width,'height',f.height,'container',f.container,'codec',f.video_codec,'streams',f.streams,'probed',f.probed_at,
        'subtitles',json((SELECT json_group_array(json_object('id',sub.id,'path',sub.path,'remote',sub.remote_id,
          'size',sub.size,'language',sub.language)) FROM library_files sub WHERE sub.owner_file_id=f.id AND sub.role='subtitle'))) AS edit
      FROM library_files f JOIN library_catalog_entries i ON i.id=f.item_id
      LEFT JOIN library_catalog_entries p ON p.id=i.parent_id
      LEFT JOIN library_catalog_entries s ON s.id=COALESCE(i.show_id,p.show_id,p.parent_id)
      LEFT JOIN member_mount_owners o ON o.local_id=f.mount_id
      LEFT JOIN member_media_observed obs ON obs.scope=COALESCE(o.scope,(SELECT scope FROM member_sync_active),'guest') AND obs.local_file=f.id
      WHERE f.mount_id NOT GLOB 'cloud:*' AND f.role='video' AND f.match_state='matched' AND i.library_type<>'pending'
      AND ((i.kind='movie' AND i.work_key IS NOT NULL) OR
           (i.kind='episode' AND s.kind='show' AND s.work_key IS NOT NULL AND i.episode_number IS NOT NULL))''',
  ]) {
    await db.customStatement(sql);
  }
  const subtitleList = """(SELECT json_group_array(json_object('id',s.id,'path',s.path,'remote',s.remote_id,
    'size',s.size,'language',s.language)) FROM library_files s WHERE s.owner_file_id=v.local_file AND s.role='subtitle')""";
  String cacheSubtitles(String owner) =>
      """UPDATE library_items SET local_details=json_set(local_details,'\$."'||$owner||'".subtitles',json(
          (SELECT $subtitleList FROM member_local_media_sources v WHERE v.local_file=$owner)))
        WHERE (scope,media_id) IN (SELECT scope,media_id FROM member_local_media_sources WHERE local_file=$owner);""";
  for (final (name, event, condition, owner) in [
    ('insert', 'INSERT', "NEW.role='subtitle'", 'NEW.owner_file_id'),
    ('update', 'UPDATE OF path,owner_file_id,remote_id,language,size', "NEW.role='subtitle'", 'NEW.owner_file_id'),
    ('delete', 'DELETE', "OLD.role='subtitle'", 'OLD.owner_file_id'),
    (
      'old_owner',
      'UPDATE OF owner_file_id',
      "OLD.role='subtitle' AND OLD.owner_file_id IS NOT NEW.owner_file_id",
      'OLD.owner_file_id',
    ),
  ]) {
    await db.customStatement(
      'CREATE TRIGGER IF NOT EXISTS media_subtitle_$name AFTER $event ON library_files WHEN $condition BEGIN ${cacheSubtitles(owner)} END',
    );
  }
  String stage(String where) =>
      '''
    INSERT INTO library_items(scope,media_id,pending,overlay,sync_mark)
    SELECT scope,media_id,json_object(CAST(local_file AS TEXT),json(edit)),
        CASE WHEN leaf_kind='episode' THEN json_object('media_id',media_id,'library_type',shelf,'seasons',json_object(CAST(sn AS TEXT),
          json_object(CAST(en AS TEXT),json_object(fid,json(edit)))))
        ELSE json_object('media_id',media_id,'library_type',shelf,'sources',json_object(fid,json(edit))) END,hex(randomblob(16))
    FROM member_local_media_sources WHERE $where
    ON CONFLICT(scope,media_id) DO UPDATE SET overlay=json_patch(library_items.overlay,excluded.overlay),pending=json_patch(library_items.pending,excluded.pending),sync_mark=excluded.sync_mark;''';
  const columns = [
    'mount_id',
    'file_key',
    'item_id',
    'match_state',
    'match_locked',
    'path',
    'remote_id',
    'size',
    'version_label',
    'work_key',
    'role',
  ];
  final changed = columns.map((c) => 'OLD.$c IS NOT NEW.$c').join(' OR ');
  const local = 'NOT EXISTS(SELECT 1 FROM member_media_projecting)';
  // Resolve from the edited leaf or show outwards, using the hierarchy and file indexes.
  // The parent lookup also covers scanner episodes whose show_id has not yet been set.
  String filesForEntry(String entry) =>
      '''local_file IN (SELECT f.id FROM library_files f INDEXED BY idx_library_files_item WHERE f.item_id IN (
        SELECT $entry.id UNION ALL SELECT id FROM library_catalog_entries WHERE $entry.kind='show' AND show_id=$entry.id
        UNION ALL SELECT ep.id FROM library_catalog_entries season
        CROSS JOIN library_catalog_entries ep INDEXED BY idx_library_items_parent ON ep.parent_id=season.id
        WHERE $entry.kind='show' AND (season.parent_id=$entry.id OR season.show_id=$entry.id) AND ep.show_id IS NULL))''';
  // Removing a former placement here changes only the local overlay. This also
  // keeps a guest's document immediately correct when the scraper changes an episode number.
  await db.customStatement("""CREATE VIEW IF NOT EXISTS member_scan_locations AS
    SELECT *,CASE WHEN leaf_kind='episode' THEN '\$.seasons."'||sn||'"."'||en||'"."'||fid||'"'
      ELSE '\$.sources."'||fid||'"' END AS json_path FROM member_local_media_sources""");
  await db.customStatement(
    """CREATE TRIGGER IF NOT EXISTS media_remove_location INSTEAD OF DELETE ON member_scan_locations
    BEGIN UPDATE library_items SET overlay=json_set(overlay,OLD.json_path,NULL),
      pending=json_remove(pending,'\$."'||OLD.local_file||'"') WHERE scope=OLD.scope AND media_id=OLD.media_id; END""",
  );
  await db.customStatement(
    """CREATE TRIGGER IF NOT EXISTS media_file_reassigned BEFORE UPDATE OF item_id ON library_files
    WHEN $local AND OLD.item_id IS NOT NEW.item_id AND OLD.item_id IS NOT NULL BEGIN
      DELETE FROM member_scan_locations WHERE local_file=OLD.id; END""",
  );
  await db.customStatement("""CREATE TRIGGER IF NOT EXISTS media_root_reidentified
    BEFORE UPDATE OF work_key,season_number,episode_number ON library_catalog_entries
    WHEN $local AND (OLD.work_key IS NOT NEW.work_key OR OLD.season_number IS NOT NEW.season_number
        OR OLD.episode_number IS NOT NEW.episode_number)
    BEGIN DELETE FROM member_scan_locations WHERE ${filesForEntry('OLD')}; END""");
  await db.customStatement(
    """CREATE TRIGGER IF NOT EXISTS media_shelf_changed AFTER UPDATE OF library_type ON library_catalog_entries
    WHEN $local AND OLD.library_type IS NOT NEW.library_type AND NEW.kind IN ('movie','show') AND NEW.library_type<>'pending'
    BEGIN UPDATE library_items SET overlay=json_set(overlay,'\$.library_type',NEW.library_type),sync_mark=hex(randomblob(16))
      WHERE scope=COALESCE((SELECT scope FROM member_sync_active),'guest') AND media_id=NEW.work_key; END""",
  );
  for (final (event, condition, name) in [
    ('INSERT', local, 'insert'),
    ('UPDATE OF ${columns.join(',')}', '$local AND ($changed)', 'update'),
  ]) {
    await db.customStatement(
      'CREATE TRIGGER IF NOT EXISTS media_file_$name AFTER $event ON library_files '
      'WHEN $condition BEGIN ${stage('local_file=NEW.id')} END',
    );
  }
  await db.customStatement('''CREATE TRIGGER IF NOT EXISTS media_work_identity
    AFTER UPDATE OF work_key,locked,season_number,episode_number ON library_catalog_entries
    WHEN $local AND (OLD.work_key IS NOT NEW.work_key OR OLD.locked IS NOT NEW.locked OR
      OLD.season_number IS NOT NEW.season_number OR OLD.episode_number IS NOT NEW.episode_number)
    BEGIN ${stage(filesForEntry('NEW'))} END''');
}
