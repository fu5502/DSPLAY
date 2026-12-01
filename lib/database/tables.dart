import 'package:drift/drift.dart';

/// Key-value cache table for media-server API responses (Plex, Jellyfin).
/// Used for offline support - stores raw JSON responses.
class ApiCache extends Table {
  /// Composite key: serverId:endpoint (e.g., "abc123:/library/metadata/12345"
  /// for Plex, "abc123:/Users/.../Items/..." for Jellyfin)
  TextColumn get cacheKey => text()();

  TextColumn get data => text()();

  /// When the row was last written ([ApiCacheSingleton.put] stamps it on
  /// every store). Read by the fresh-cache-first playback metadata gate,
  /// [ApiCacheSingleton.getIfFresh].
  DateTimeColumn get cachedAt => dateTime().withDefault(currentDateAndTime)();

  /// Whether this item is pinned for offline access
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {cacheKey};
}

@DataClassName('DownloadQueueItem')
class DownloadQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get mediaGlobalKey => text().unique()();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  IntColumn get addedAt => integer()();
  BoolColumn get downloadSubtitles => boolean().withDefault(const Constant(true))();
  BoolColumn get downloadArtwork => boolean().withDefault(const Constant(true))();
}

@DataClassName('DownloadedMediaItem')
@TableIndex(name: 'idx_downloaded_media_status', columns: {#status})
@TableIndex(name: 'idx_downloaded_media_server', columns: {#serverId})
@TableIndex(name: 'idx_downloaded_media_parent', columns: {#parentRatingKey})
@TableIndex(name: 'idx_downloaded_media_grandparent', columns: {#grandparentRatingKey})
class DownloadedMedia extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get serverId => text()();
  // Downloads are intentionally app-wide/shared, keyed by the public
  // serverId:ratingKey globalKey below. For Jellyfin, clientScopeId records
  // which scoped client produced the cached metadata/download request; it is
  // not part of download ownership and must not be used to hide or duplicate
  // the physical downloaded item per user/profile.
  TextColumn get clientScopeId => text().nullable()();
  TextColumn get ratingKey => text()();
  TextColumn get globalKey => text().unique()();
  TextColumn get type => text()();
  TextColumn get parentRatingKey => text().nullable()();
  TextColumn get grandparentRatingKey => text().nullable()();
  IntColumn get status => integer()();
  IntColumn get progress => integer().withDefault(const Constant(0))();
  IntColumn get totalBytes => integer().nullable()();
  IntColumn get downloadedBytes => integer().withDefault(const Constant(0))();
  TextColumn get videoFilePath => text().nullable()();

  /// Stored paths of the files after the first when the downloaded version is
  /// stacked across several files (Plex `Part 2`, `Part 3`), as a JSON array in
  /// playback order. Each entry has the same stored form as [videoFilePath]
  /// (relative path or SAF `content://` URI), or is null while that file is
  /// not stored yet. Null for single-file downloads and rows from before v24.
  TextColumn get additionalPartPaths => text().nullable()();
  TextColumn get safRootUri => text().nullable()();
  TextColumn get thumbPath => text().nullable()();
  IntColumn get downloadedAt => integer().nullable()();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get bgTaskId => text().nullable()();
  IntColumn get mediaIndex => integer().withDefault(const Constant(0))();
  TextColumn get mediaSourceId => text().nullable()();

  /// Owning library identity, stamped at enqueue time so downloads can be
  /// grouped/filtered by library while offline. Plex items carry
  /// librarySectionID/Title natively; Jellyfin resolves them via ancestors.
  /// Null for rows enqueued before v23 or when resolution was skipped/failed.
  TextColumn get libraryId => text().nullable()();
  TextColumn get libraryTitle => text().nullable()();
}

/// Profile ownership for shared physical downloads.
///
/// [DownloadedMedia] stores one physical row per public serverId:ratingKey so
/// files are deduped across profiles. This table controls which active profile
/// can see/use that shared row.
@DataClassName('DownloadOwnerItem')
@TableIndex(name: 'idx_download_owners_profile', columns: {#profileId})
@TableIndex(name: 'idx_download_owners_global_key', columns: {#globalKey})
class DownloadOwners extends Table {
  TextColumn get profileId => text()();
  TextColumn get globalKey => text()();
  TextColumn get backend => text().nullable()();
  TextColumn get clientScopeId => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {profileId, globalKey};
}

/// Persistent sync rules for auto-downloading unwatched episodes.
///
/// Each rule keeps a rolling window of N unwatched episodes for a show/season,
/// or mirrors the current contents of a collection/playlist.
/// Rules are owned by the active top-level profile. Downloads remain app-wide
/// and shared by public serverId:ratingKey identity, but rule ownership must not
/// cross users because Jellyfin permissions and watch state are user-scoped.
@DataClassName('SyncRuleItem')
@TableIndex(name: 'idx_sync_rules_profile', columns: {#profileId})
class SyncRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get profileId => text().withDefault(const Constant(''))();
  TextColumn get serverId => text()();
  TextColumn get ratingKey => text()();
  TextColumn get globalKey => text().unique()();
  TextColumn get targetType => text()(); // 'show', 'season', 'collection', 'playlist'
  IntColumn get episodeCount => integer()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get lastExecutedAt => integer().nullable()();
  IntColumn get mediaIndex => integer().withDefault(const Constant(0))();
  TextColumn get downloadFilter => text().withDefault(const Constant('unwatched'))();
  BoolColumn get includeSpecials => boolean().withDefault(const Constant(true))();

  /// Gates collection/playlist backfill into [SyncRuleDownloads] before
  /// destructive cleanup. Show/season coverage is re-derived from
  /// [DownloadedMedia] ancestry at cleanup time regardless of this value.
  BoolColumn get downloadLinksInitialized => boolean().withDefault(const Constant(false))();
}

/// Downloads covered by a sync rule for one profile.
///
/// Links are retained when list membership changes so removing a rule can
/// clean up items it previously synced without re-fetching the list. A
/// download may be linked to multiple rules.
@DataClassName('SyncRuleDownloadItem')
@TableIndex(name: 'idx_sync_rule_downloads_profile_key', columns: {#profileId, #downloadGlobalKey})
class SyncRuleDownloads extends Table {
  IntColumn get syncRuleId => integer().references(SyncRules, #id, onDelete: KeyAction.cascade)();
  TextColumn get profileId => text()();
  TextColumn get downloadGlobalKey => text()();

  @override
  Set<Column> get primaryKey => {syncRuleId, downloadGlobalKey};
}

/// Which collections hold a profile's downloaded movies and shows, so the
/// downloads screen can group them while offline.
///
/// One row per collection that holds at least one downloaded title.
/// [memberIds] is a JSON array of those titles' ids (movie or show) in the
/// collection's own order. The collection's display metadata and artwork are
/// pinned in [ApiCache] the way a downloaded episode's show is.
@DataClassName('DownloadCollectionItem')
class DownloadCollections extends Table {
  TextColumn get profileId => text()();
  TextColumn get serverId => text()();
  TextColumn get collectionId => text()();
  TextColumn get memberIds => text()();

  @override
  Set<Column> get primaryKey => {profileId, serverId, collectionId};
}

/// The last successful [DownloadCollections] refresh per profile and server.
/// [checkedIds] is a JSON array of the downloaded title ids it looked up, so
/// a title downloaded since triggers a refresh before [syncedAt] goes stale.
@DataClassName('DownloadCollectionSyncItem')
class DownloadCollectionSyncs extends Table {
  TextColumn get profileId => text()();
  TextColumn get serverId => text()();
  IntColumn get syncedAt => integer()();
  TextColumn get checkedIds => text()();

  @override
  Set<Column> get primaryKey => {profileId, serverId};
}

/// User-configured storage locations — see `StorageMount`.
///
/// One row per mounted local folder, SMB share, WebDAV collection or cloud
/// drive. The local media library is scanned out of these.
@DataClassName('MountRow')
class Mounts extends Table {
  /// Generated UUID.
  TextColumn get id => text()();

  /// Driver kind: `'local'`, `'webdav'`, `'quark'` or `'smb'`.
  TextColumn get kind => text()();

  /// User-visible label.
  TextColumn get displayName => text()();

  /// How the scanner classifies content: `'auto'`, `'movie'`, `'show'` or `'anime'`.
  /// Unused: mounts no longer carry a type, the scraper picks each title's
  /// shelf. Kept so the table needs no rebuild.
  TextColumn get libraryType => text().withDefault(const Constant('auto'))();

  /// Driver-specific, non-sensitive settings as a JSON object.
  TextColumn get configJson => text()();

  /// Credentials as a JSON object, encrypted by `CredentialVault`. Empty when
  /// the mount has none.
  TextColumn get secrets => text().withDefault(const Constant(''))();

  /// Timestamp this mount was added (milliseconds since epoch).
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Locally cached online subtitles downloaded via `OnlineSubtitleService`.
@DataClassName('DownloadedOnlineSubtitleRow')
class DownloadedOnlineSubtitles extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Global media key (`serverId:itemId`) or standalone id.
  TextColumn get itemGlobalKey => text()();

  /// Optional version/source id to disambiguate multi-version items.
  TextColumn get mediaSourceId => text().nullable()();

  /// Provider id (`xunlei`, `assrt`, `subdl`, `opensubtitles`).
  TextColumn get provider => text()();

  /// Provider-scoped subtitle id.
  TextColumn get remoteId => text()();

  /// Human-readable subtitle title for track menus.
  TextColumn get title => text()();

  /// Normalized ISO 639-1 language code (e.g. `zh`, `en`).
  TextColumn get language => text().nullable()();

  /// File extension (`srt`, `ass`, `ssa`, `vtt`).
  TextColumn get format => text()();

  /// Relative path under `<ApplicationSupportDirectory>/online_subtitles/`.
  TextColumn get relativePath => text()();

  /// SHA-256 hex digest of the UTF-8 subtitle content.
  TextColumn get sha256 => text()();

  /// Whether this subtitle should be pre-selected on the next playback open.
  BoolColumn get isSelected => boolean().withDefault(const Constant(false))();

  /// Timestamp when cached (milliseconds since epoch).
  IntColumn get createdAt => integer()();
}
