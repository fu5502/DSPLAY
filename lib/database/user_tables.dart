import 'package:drift/drift.dart';

/// Persisted media-server connections.
///
/// One row per "connection" the user has added — a Plex account (with its
/// discovered servers and active Home profile) or a single MediaBrowser
/// server/user. The [configJson] payload is backend-specific and parsed by the
/// [Connection] sealed class.
@DataClassName('ConnectionRow')
@TableIndex(name: 'idx_connections_kind', columns: {#kind})
class Connections extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get displayName => text()();
  TextColumn get configJson => text()();
  IntColumn get createdAt => integer()();
  IntColumn get lastAuthenticatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Top-level local profiles — see [Profile].
@DataClassName('ProfileRow')
@TableIndex(name: 'idx_profiles_kind', columns: {#kind})
class Profiles extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get displayName => text()();
  TextColumn get avatarThumbUrl => text().nullable()();
  TextColumn get configJson => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get lastUsedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Many-to-many join between [Profiles] and [Connections], carrying the
/// per-profile user-level token used when the profile is active.
@DataClassName('ProfileConnectionRow')
@TableIndex(name: 'idx_profile_connections_connection_id', columns: {#connectionId})
@TableIndex(name: 'idx_profile_connections_profile_id', columns: {#profileId})
class ProfileConnections extends Table {
  TextColumn get profileId => text()();
  TextColumn get connectionId => text().references(Connections, #id, onDelete: KeyAction.cascade)();
  TextColumn get userToken => text().withDefault(const Constant(''))();
  TextColumn get userIdentifier => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get tokenAcquiredAt => integer().nullable()();
  IntColumn get lastUsedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {profileId, connectionId};
}

/// Queue for offline watch progress and manual watch actions for external media
/// servers (Plex / Jellyfin / Emby).
@DataClassName('OfflineWatchProgressItem')
@TableIndex(name: 'idx_offline_watch_progress_server', columns: {#serverId})
@TableIndex(name: 'idx_offline_watch_progress_profile', columns: {#profileId})
class OfflineWatchProgress extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get profileId => text().nullable()();
  TextColumn get serverId => text()();
  TextColumn get clientScopeId => text().nullable()();
  TextColumn get ratingKey => text()();
  TextColumn get globalKey => text()();
  TextColumn get actionType => text()();
  IntColumn get viewOffset => integer().nullable()();
  IntColumn get duration => integer().nullable()();
  BoolColumn get shouldMarkWatched => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get syncAttempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// Last music session per profile, restored paused on the next launch (#2148).
@DataClassName('MusicSessionRow')
class MusicSessions extends Table {
  TextColumn get profileId => text()();
  TextColumn get queueJson => text()();
  TextColumn get orderJson => text()();
  IntColumn get cursor => integer()();
  BoolColumn get shuffled => boolean().withDefault(const Constant(false))();
  TextColumn get repeatMode => text().withDefault(const Constant('off'))();
  TextColumn get contextTitle => text().nullable()();
  TextColumn get contextKind => text().nullable()();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {profileId};
}

/// Key-value state for app session tokens, device identity, LAN pairing, and
/// external mirror snapshots.
@DataClassName('SyncMetadataRow')
class SyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Durable watch state truth for the local library, natively partitioned by
/// account [scope] (`'guest'` or `'member:<accountId>'`) and indexed by stable
/// business [stateKey]. Completely independent of disposable catalog row ids.
@DataClassName('UserWatchStateRow')
@TableIndex(
  name: 'idx_user_watch_states_scope_identity',
  columns: {#scope, #source, #kind, #provider, #externalId},
)
class UserWatchStates extends Table {
  TextColumn get scope => text().withDefault(const Constant('guest'))();
  TextColumn get stateKey => text()();
  TextColumn get source => text()();
  TextColumn get kind => text()();
  TextColumn get provider => text()();
  TextColumn get externalId => text()();
  IntColumn get seasonNumber => integer().withDefault(const Constant(-1))();
  IntColumn get episodeNumber => integer().withDefault(const Constant(-1))();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  IntColumn get durationMs => integer().nullable()();
  BoolColumn get watched => boolean().withDefault(const Constant(false))();
  IntColumn get playCount => integer().withDefault(const Constant(0))();
  IntColumn get lastPlayedAt => integer().nullable()();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
  BoolColumn get hiddenFromContinue => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {scope, stateKey};
}

/// User-created playlists and collections, keyed by `(scope, id)` where [id]
/// is a stable UUID shared directly with the sync server.
///
/// Scraper-generated TMDB collections (`tmdbId != null`) are derived catalog
/// metadata and live in `ttplay_library.db`, not here.
@DataClassName('UserListRow')
@TableIndex(name: 'idx_user_lists_scope_kind', columns: {#scope, #kind})
class UserLists extends Table {
  TextColumn get scope => text().withDefault(const Constant('guest'))();
  TextColumn get id => text()();

  /// `'collection'` or `'playlist'`.
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get summary => text().nullable()();
  TextColumn get posterSource => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {scope, id};
}

/// Entries of a [UserLists] row, addressed by stable `workKey` + season/episode
/// coordinates rather than transient local catalog row ids.
@DataClassName('UserListEntryRow')
@TableIndex(name: 'idx_user_list_entries_work', columns: {#scope, #workKey})
class UserListEntries extends Table {
  TextColumn get scope => text().withDefault(const Constant('guest'))();
  TextColumn get listId => text()();

  /// Canonical entry key (`workKey` or `$workKey:s$season:e$episode`).
  TextColumn get entryKey => text()();
  TextColumn get workKey => text()();
  IntColumn get seasonNumber => integer().withDefault(const Constant(-1))();
  IntColumn get episodeNumber => integer().withDefault(const Constant(-1))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get addedAt => integer()();

  @override
  Set<Column> get primaryKey => {scope, listId, entryKey};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (scope, list_id) REFERENCES user_lists(scope, id) ON DELETE CASCADE',
  ];
}

/// Synced per-account / per-work preferences (playback speed, subtitle offset,
/// intro/outro skip, track preferences, cloud settings), isolated by [scope].
@DataClassName('UserKvEntryRow')
@TableIndex(name: 'idx_user_kv_scope_ns', columns: {#scope, #syncScope, #namespace})
class UserKvEntries extends Table {
  TextColumn get scope => text().withDefault(const Constant('guest'))();

  /// Sync scope wire name (`'account'` or `'household'`).
  TextColumn get syncScope => text()();
  TextColumn get namespace => text()();
  TextColumn get itemKey => text()();
  TextColumn get workKey => text().nullable()();
  TextColumn get valueJson => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {scope, syncScope, namespace, itemKey};
}

/// Durable outbound mutation queue for personal user data (`progress`,
/// `favorite`, `kv`, `list`, `entry`), committed atomically in the same
/// [UserDatabase] transaction as the local state mutation.
@DataClassName('UserSyncOutboxRow')
class UserSyncOutbox extends Table {
  TextColumn get scope => text()();
  TextColumn get kind => text()();
  TextColumn get k => text()();
  TextColumn get op => text()();
  TextColumn get body => text()();
  IntColumn get baseRev => integer().withDefault(const Constant(0))();
  TextColumn get failure => text().nullable()();

  @override
  Set<Column> get primaryKey => {scope, kind, k};
}

/// Highest server `updated_at` revision observed per `(scope, coords)` for
/// optimistic concurrency on watch-progress uploads.
@DataClassName('UserWatchRevisionRow')
class UserWatchRevisions extends Table {
  TextColumn get scope => text()();
  TextColumn get k => text()();
  IntColumn get rev => integer()();

  @override
  Set<Column> get primaryKey => {scope, k};
}

/// Control metadata owned by [UserDatabase]: active account scope, guest import
/// owner, known scopes, monotonic `projection_rev`, and user-state sync cursors.
@DataClassName('UserStateMetaRow')
class UserStateMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
