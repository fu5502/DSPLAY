import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../library_cloud/member_sync_outbox.dart';
import '../media/work_identity.dart';
import 'deterministic_keys.dart';
import 'library_repository.dart';

typedef LocalWorkCoordinates = ({WorkIdentity work, int season, int episode});

/// Persists durable watch state truth inside the independent [UserDatabase]
/// (`ttplay_user.db`) and projects it unidirectionally onto the disposable
/// catalog tables (`library_user_states`, `library_work_bindings`, and
/// user-owned `library_lists`/`library_list_items`) in [AppDatabase].
///
/// Unidirectional flow:
/// 1. Every user mutation commits atomically in [UserDatabase] (state + outbox
///    + monotonic `projection_rev`).
/// 2. The catalog projection in [AppDatabase] is refreshed from that truth.
/// 3. If [AppDatabase] is wiped, rebuilt, or lags behind `projection_rev`,
///    [reconcileProjection] deterministically replays all projections from
///    [UserDatabase] without touching the durable truth.
class LibraryWatchStateStore {
  LibraryWatchStateStore(this.db);

  final AppDatabase db;
  UserDatabase get _userDb => db.userDb;

  Future<WorkIdentity?> resolveWork(int itemId) async {
    final item = await _item(itemId);
    if (item == null) {
      if (itemId >= 0) return null;
      final row = (await LibraryRepository(db).documents.view(itemId))?.item;
      final key = row?.workKey;
      return key == null ? null : WorkIdentity.fromCloudWorkKey(key.split(RegExp(r':s[0-9]+(?:$|:)')).first);
    }
    var work = item;
    if (item.kind == 'episode' || item.kind == 'season') {
      final parent = item.parentId == null ? null : await _item(item.parentId!);
      final showId = item.showId ?? (item.kind == 'season' ? item.parentId : parent?.parentId);
      final show = showId == null ? null : await _item(showId);
      if (show == null || show.kind != 'show') return null;
      work = show;
    }
    if (work.scrapedAt == null || work.libraryType == 'pending') return null;
    // Work-wide settings need a matched series, not a numbered episode.
    return WorkIdentity.resolve(
      source: WorkIdentity.localSource,
      kind: work.kind,
      tmdbId: work.tmdbId,
      imdbId: work.imdbId,
      tvdbId: work.tvdbId,
      bangumiId: work.bangumiId,
      doubanId: work.doubanId,
    );
  }

  /// Resolves stable `(work, season, episode)` coordinates for a catalog item,
  /// or `null` when the item is unmatched/pending.
  Future<LocalWorkCoordinates?> resolveItemCoordinates(int itemId) async {
    final item = await _item(itemId);
    if (item == null) return null;
    return _identity(item);
  }

  Future<LibraryItemRow?> _item(int id) =>
      (db.select(db.libraryItems)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<LocalWorkCoordinates?> _identity(LibraryItemRow item) async {
    var work = item;
    var season = -1;
    var episode = -1;
    if (item.kind == 'episode' || item.kind == 'season') {
      final parent = item.parentId == null ? null : await _item(item.parentId!);
      final showId = item.showId ?? (item.kind == 'season' ? item.parentId : parent?.parentId);
      final show = showId == null ? null : await _item(showId);
      if (show == null || show.kind != 'show') return null;
      work = show;
      season = item.seasonNumber ?? parent?.seasonNumber ?? -1;
      if (season < 0) return null;
      if (item.kind == 'episode') {
        episode = item.episodeNumber ?? -1;
        if (episode < 0) return null;
      }
    }
    if (work.scrapedAt == null || work.libraryType == 'pending') return null;
    final identity = WorkIdentity.resolve(
      source: WorkIdentity.localSource,
      kind: work.kind,
      tmdbId: work.tmdbId,
      imdbId: work.imdbId,
      tvdbId: work.tvdbId,
      bangumiId: work.bangumiId,
      doubanId: work.doubanId,
    );
    return identity == null ? null : (work: identity, season: season, episode: episode);
  }

  LocalWorkCoordinates? _identityFromLookup(LibraryItemRow item, LibraryItemRow? Function(int id) lookup) {
    var work = item;
    var season = -1;
    var episode = -1;
    if (item.kind == 'episode' || item.kind == 'season') {
      final parent = item.parentId == null ? null : lookup(item.parentId!);
      final showId = item.showId ?? (item.kind == 'season' ? item.parentId : parent?.parentId);
      final show = showId == null ? null : lookup(showId);
      if (show == null || show.kind != 'show') return null;
      work = show;
      season = item.seasonNumber ?? parent?.seasonNumber ?? -1;
      if (season < 0) return null;
      if (item.kind == 'episode') {
        episode = item.episodeNumber ?? -1;
        if (episode < 0) return null;
      }
    }
    if (work.scrapedAt == null || work.libraryType == 'pending') return null;
    final identity = WorkIdentity.resolve(
      source: WorkIdentity.localSource,
      kind: work.kind,
      tmdbId: work.tmdbId,
      imdbId: work.imdbId,
      tvdbId: work.tvdbId,
      bangumiId: work.bangumiId,
      doubanId: work.doubanId,
    );
    return identity == null ? null : (work: identity, season: season, episode: episode);
  }

  static bool _matchesProjected(LibraryUserStateRow current, UserWatchStateRow saved) =>
      current.positionMs == saved.positionMs &&
      current.durationMs == saved.durationMs &&
      current.watched == saved.watched &&
      current.playCount == saved.playCount &&
      current.lastPlayedAt == saved.lastPlayedAt &&
      current.favorite == saved.favorite &&
      current.hiddenFromContinue == saved.hiddenFromContinue &&
      current.updatedAt == saved.updatedAt;

  Future<UserWatchStateRow?> read(String key, {String? scope}) async {
    final effectiveScope = scope ?? await _userDb.activeScope();
    return (_userDb.select(
      _userDb.userWatchStates,
    )..where((t) => t.scope.equals(effectiveScope) & t.stateKey.equals(key))).getSingleOrNull();
  }

  /// Atomically commits a local watch-state mutation + sync outbox row inside
  /// [UserDatabase], then projects the committed state onto [AppDatabase].
  /// Returns `false` when [itemId] is not a matched/scraped work.
  Future<bool> writeLocalState({
    required int itemId,
    required LibraryUserStatesCompanion changes,
    bool stageFavorite = false,
  }) async {
    final item = await _item(itemId);
    if (item == null) return false;
    final identity = await _identity(item);
    if (identity == null) return false;

    final scope = await _userDb.activeScope();
    final key = identity.work.stateKey(season: identity.season, episode: identity.episode);
    final clockNow = clock.now().millisecondsSinceEpoch;

    final committed = await _userDb.transaction<({UserWatchStateRow row, int rev})>(() async {
      final existing = await (_userDb.select(
        _userDb.userWatchStates,
      )..where((t) => t.scope.equals(scope) & t.stateKey.equals(key))).getSingleOrNull();
      final now = existing != null ? math.max(clockNow, existing.updatedAt + 1) : clockNow;
      final merged = UserWatchStateRow(
        scope: scope,
        stateKey: key,
        source: identity.work.source,
        kind: identity.work.kind,
        provider: identity.work.provider,
        externalId: identity.work.externalId,
        seasonNumber: identity.season,
        episodeNumber: identity.episode,
        positionMs: changes.positionMs.present ? changes.positionMs.value : (existing?.positionMs ?? 0),
        durationMs: changes.durationMs.present ? changes.durationMs.value : existing?.durationMs,
        watched: changes.watched.present ? changes.watched.value : (existing?.watched ?? false),
        playCount: changes.playCount.present ? changes.playCount.value : (existing?.playCount ?? 0),
        lastPlayedAt: changes.lastPlayedAt.present ? changes.lastPlayedAt.value : existing?.lastPlayedAt,
        favorite: changes.favorite.present ? changes.favorite.value : (existing?.favorite ?? false),
        hiddenFromContinue: changes.hiddenFromContinue.present
            ? changes.hiddenFromContinue.value
            : (existing?.hiddenFromContinue ?? false),
        updatedAt: now,
      );
      await _userDb.into(_userDb.userWatchStates).insertOnConflictUpdate(merged);
      await MemberSyncOutbox.stageWatchStateInUserDb(
        _userDb,
        scope: scope,
        work: identity.work,
        seasonNumber: identity.season,
        episodeNumber: identity.episode,
        state: merged,
        favorite: stageFavorite,
      );
      final rev = await _userDb.bumpProjectionRev();
      return (row: merged, rev: rev);
    });

    await _projectStateAndAdvance(
      scope: scope,
      rev: committed.rev,
      stateKey: key,
      saved: committed.row,
      explicitItemId: itemId,
    );
    return true;
  }

  /// Reconciles catalog projections (`library_user_states`,
  /// `library_work_bindings`, and user-owned `library_lists`/`library_list_items`)
  /// from [UserDatabase] for the active scope.
  ///
  /// Uses `(scope, projection_rev)` as a fast-path watermark so cold starts
  /// with an already-consistent catalog skip full-table scanning.
  Future<int> reconcileProjection({bool force = false}) async {
    final scope = await _userDb.activeScope();
    final targetRev = await _userDb.projectionRev();
    if (!force) {
      final watermark = await db.readProjectionWatermark();
      if (watermark != null && watermark.scope == scope && watermark.rev == targetRev) {
        return 0;
      }
    }

    final savedStates = await (_userDb.select(_userDb.userWatchStates)..where((t) => t.scope.equals(scope))).get();
    final savedLists = await (_userDb.select(_userDb.userLists)..where((t) => t.scope.equals(scope))).get();
    final savedEntries = await (_userDb.select(
      _userDb.userListEntries,
    )..where((t) => t.scope.equals(scope))..orderBy([(t) => OrderingTerm.asc(t.sortOrder)])).get();

    return db.transaction(() async {
      final items = await db.select(db.libraryItems).get();
      final bindings = await db.select(db.libraryWorkBindings).get();
      final userStates = await db.select(db.libraryUserStates).get();

      final itemById = <int, LibraryItemRow>{for (final item in items) item.id: item};
      final bindingByItemId = <int, String>{for (final b in bindings) b.itemId: b.stateKey};
      final savedByKey = <String, UserWatchStateRow>{for (final s in savedStates) s.stateKey: s};
      final userStateByItemId = <int, LibraryUserStateRow>{for (final u in userStates) u.itemId: u};

      final staleBindingItemIds = <int>[];
      final staleStateItemIds = <int>[];
      final upsertBindings = <LibraryWorkBindingsCompanion>[];
      final upsertUserStates = <LibraryUserStatesCompanion>[];
      final itemIdByWorkKey = <String, int>{};

      for (final item in items) {
        if (item.workKey != null && item.workKey!.isNotEmpty) {
          itemIdByWorkKey[DeterministicKeys.canonicalizeWorkKey(item.workKey!)] = item.id;
        }
        final identity = _identityFromLookup(item, (id) => itemById[id]);
        final existingBindingKey = bindingByItemId[item.id];
        final existingUser = userStateByItemId[item.id];

        if (identity == null) {
          if (existingBindingKey != null) {
            staleBindingItemIds.add(item.id);
          }
          if (existingUser != null) {
            staleStateItemIds.add(item.id);
          }
          continue;
        }

        final key = identity.work.stateKey(season: identity.season, episode: identity.episode);
        final saved = savedByKey[key];
        final bindingChanged = existingBindingKey != key;
        if (bindingChanged) {
          upsertBindings.add(LibraryWorkBindingsCompanion.insert(itemId: Value(item.id), stateKey: key));
        }
        if (saved == null) {
          if (existingUser != null) staleStateItemIds.add(item.id);
        } else if (bindingChanged || existingUser == null || !_matchesProjected(existingUser, saved)) {
          upsertUserStates.add(
            LibraryUserStatesCompanion.insert(
              itemId: Value(item.id),
              positionMs: Value(saved.positionMs),
              durationMs: Value(saved.durationMs),
              watched: Value(saved.watched),
              playCount: Value(saved.playCount),
              lastPlayedAt: Value(saved.lastPlayedAt),
              favorite: Value(saved.favorite),
              hiddenFromContinue: Value(saved.hiddenFromContinue),
              updatedAt: saved.updatedAt,
            ),
          );
        }
      }

      const deleteChunkSize = 500;
      for (var i = 0; i < staleStateItemIds.length; i += deleteChunkSize) {
        final chunk = staleStateItemIds.sublist(i, math.min(i + deleteChunkSize, staleStateItemIds.length));
        await (db.delete(db.libraryUserStates)..where((t) => t.itemId.isIn(chunk))).go();
      }
      for (var i = 0; i < staleBindingItemIds.length; i += deleteChunkSize) {
        final chunk = staleBindingItemIds.sublist(i, math.min(i + deleteChunkSize, staleBindingItemIds.length));
        await (db.delete(db.libraryWorkBindings)..where((t) => t.itemId.isIn(chunk))).go();
      }
      if (upsertBindings.isNotEmpty || upsertUserStates.isNotEmpty) {
        await db.batch((batch) {
          if (upsertBindings.isNotEmpty) {
            batch.insertAllOnConflictUpdate(db.libraryWorkBindings, upsertBindings);
          }
          if (upsertUserStates.isNotEmpty) {
            batch.insertAllOnConflictUpdate(db.libraryUserStates, upsertUserStates);
          }
        });
      }

      // Project user-owned playlists/collections while leaving TMDB scraper
      // collections (`userListId == null`) untouched.
      await _reconcileUserListsInTx(
        savedLists: savedLists,
        savedEntries: savedEntries,
        items: items,
        itemIdByWorkKey: itemIdByWorkKey,
      );

      await db.writeProjectionWatermark(scope, targetRev);
      return items.length;
    });
  }

  /// Backward-compatible alias forcing a full projection reconciliation.
  Future<int> restoreAll() => reconcileProjection(force: true);

  Future<void> _reconcileUserListsInTx({
    required List<UserListRow> savedLists,
    required List<UserListEntryRow> savedEntries,
    required List<LibraryItemRow> items,
    required Map<String, int> itemIdByWorkKey,
  }) async {
    final existingProjected = await (db.select(db.libraryLists)..where((t) => t.userListId.isNotNull())).get();
    final existingByUuid = <String, LibraryListRow>{
      for (final row in existingProjected)
        if (row.userListId != null) row.userListId!: row,
    };
    final activeUuids = {for (final l in savedLists) l.id};

    // Remove projected user lists that do not belong to this scope anymore.
    final staleIds = [
      for (final row in existingProjected)
        if (row.userListId == null || !activeUuids.contains(row.userListId)) row.id,
    ];
    if (staleIds.isNotEmpty) {
      await (db.delete(db.libraryLists)..where((t) => t.id.isIn(staleIds))).go();
    }

    final entriesByListId = <String, List<UserListEntryRow>>{};
    for (final e in savedEntries) {
      entriesByListId.putIfAbsent(e.listId, () => <UserListEntryRow>[]).add(e);
    }

    // Build fallback episode index (showWorkKey, season, episode) -> itemId.
    final epItemIdByCoords = <(String, int, int), int>{};
    final itemById = <int, LibraryItemRow>{for (final i in items) i.id: i};
    for (final i in items) {
      if (i.kind != 'episode' || i.seasonNumber == null || i.episodeNumber == null) continue;
      final show = i.showId == null ? null : itemById[i.showId!];
      final showWk = show?.workKey;
      if (showWk != null && showWk.isNotEmpty) {
        epItemIdByCoords[(DeterministicKeys.canonicalizeWorkKey(showWk), i.seasonNumber!, i.episodeNumber!)] = i.id;
      }
    }

    for (final ul in savedLists) {
      final existing = existingByUuid[ul.id];
      final int localListId;
      if (existing != null) {
        localListId = existing.id;
        if (existing.kind != ul.kind ||
            existing.title != ul.title ||
            existing.summary != ul.summary ||
            existing.posterSource != ul.posterSource ||
            existing.updatedAt != ul.updatedAt) {
          await (db.update(db.libraryLists)..where((t) => t.id.equals(localListId))).write(
            LibraryListsCompanion(
              kind: Value(ul.kind),
              title: Value(ul.title),
              summary: Value(ul.summary),
              posterSource: Value(ul.posterSource),
              updatedAt: Value(ul.updatedAt),
            ),
          );
        }
      } else {
        localListId = await db
            .into(db.libraryLists)
            .insert(
              LibraryListsCompanion.insert(
                kind: ul.kind,
                title: ul.title,
                summary: Value(ul.summary),
                posterSource: Value(ul.posterSource),
                userListId: Value(ul.id),
                createdAt: ul.createdAt,
                updatedAt: ul.updatedAt,
              ),
            );
      }

      final listEntries = entriesByListId[ul.id] ?? const [];
      final desiredPairs = <(int, int)>[];
      final seenItemIds = <int>{};
      for (final entry in listEntries) {
        final canonicalEntryKey = DeterministicKeys.canonicalizeWorkKey(entry.entryKey);
        var resolvedItemId = itemIdByWorkKey[canonicalEntryKey];
        if (resolvedItemId == null && entry.episodeNumber >= 0) {
          final canonicalWk = DeterministicKeys.canonicalizeWorkKey(entry.workKey);
          final s = entry.seasonNumber < 0 ? 0 : entry.seasonNumber;
          resolvedItemId = epItemIdByCoords[(canonicalWk, s, entry.episodeNumber)];
        }
        if (resolvedItemId == null || !seenItemIds.add(resolvedItemId)) continue;
        desiredPairs.add((resolvedItemId, entry.sortOrder));
      }
      final existingEntries =
          await (db.select(db.libraryListItems)
                ..where((t) => t.listId.equals(localListId))
                ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.itemId)]))
              .get();
      var matches = existingEntries.length == desiredPairs.length;
      if (matches) {
        for (var i = 0; i < desiredPairs.length; i++) {
          if (existingEntries[i].itemId != desiredPairs[i].$1 || existingEntries[i].sortOrder != desiredPairs[i].$2) {
            matches = false;
            break;
          }
        }
      }
      if (!matches) {
        await (db.delete(db.libraryListItems)..where((t) => t.listId.equals(localListId))).go();
        for (final pair in desiredPairs) {
          await db
              .into(db.libraryListItems)
              .insert(
                LibraryListItemsCompanion.insert(listId: localListId, itemId: pair.$1, sortOrder: Value(pair.$2)),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }
    }
  }

  /// Projects watch states and matching user-list entries for [id] and its
  /// children after a catalog insert/update/anchor.
  Future<void> restoreItemAndChildren(int id) async {
    final items = await (db.select(
      db.libraryItems,
    )..where((t) => t.id.equals(id) | t.showId.equals(id) | t.parentId.equals(id))).get();
    if (items.isEmpty) return;

    final scope = await _userDb.activeScope();
    final coordsByItemId = <int, LocalWorkCoordinates?>{};
    final stateKeys = <String>{};
    final entryKeys = <String>{};
    for (final item in items) {
      final identity = await _identity(item);
      coordsByItemId[item.id] = identity;
      if (identity != null) {
        stateKeys.add(identity.work.stateKey(season: identity.season, episode: identity.episode));
        final wk = identity.work.cloudWorkKey;
        final ek = identity.episode >= 0 ? '$wk:s${identity.season}:e${identity.episode}' : wk;
        entryKeys.add(ek);
      }
      if (item.workKey != null && item.workKey!.isNotEmpty) {
        entryKeys.add(DeterministicKeys.canonicalizeWorkKey(item.workKey!));
      }
    }

    final savedMap = <String, UserWatchStateRow>{};
    if (stateKeys.isNotEmpty) {
      final rows = await (_userDb.select(
        _userDb.userWatchStates,
      )..where((t) => t.scope.equals(scope) & t.stateKey.isIn(stateKeys))).get();
      for (final row in rows) {
        savedMap[row.stateKey] = row;
      }
    }

    final matchingListEntries = entryKeys.isEmpty
        ? const <UserListEntryRow>[]
        : await (_userDb.select(
            _userDb.userListEntries,
          )..where((t) => t.scope.equals(scope) & t.entryKey.isIn(entryKeys))).get();
    final neededListIds = {for (final e in matchingListEntries) e.listId};
    final matchingLists = neededListIds.isEmpty
        ? const <UserListRow>[]
        : await (_userDb.select(
            _userDb.userLists,
          )..where((t) => t.scope.equals(scope) & t.id.isIn(neededListIds))).get();

    await db.transaction(() async {
      for (final item in items) {
        final identity = coordsByItemId[item.id];
        final binding = await (db.select(
          db.libraryWorkBindings,
        )..where((t) => t.itemId.equals(item.id))).getSingleOrNull();
        if (identity == null) {
          if (binding != null) {
            await (db.delete(db.libraryUserStates)..where((t) => t.itemId.equals(item.id))).go();
            await (db.delete(db.libraryWorkBindings)..where((t) => t.itemId.equals(item.id))).go();
          }
          continue;
        }
        final key = identity.work.stateKey(season: identity.season, episode: identity.episode);
        final saved = savedMap[key];
        if (binding?.stateKey != key) {
          await (db.delete(db.libraryUserStates)..where((t) => t.itemId.equals(item.id))).go();
          await db
              .into(db.libraryWorkBindings)
              .insertOnConflictUpdate(LibraryWorkBindingsCompanion.insert(itemId: Value(item.id), stateKey: key));
        }
        if (saved != null) await _project(item.id, saved);
      }

      if (matchingListEntries.isNotEmpty) {
        final localListIdByUuid = <String, int>{};
        for (final ul in matchingLists) {
          final existing = await (db.select(
            db.libraryLists,
          )..where((t) => t.userListId.equals(ul.id))).getSingleOrNull();
          if (existing != null) {
            localListIdByUuid[ul.id] = existing.id;
          } else {
            localListIdByUuid[ul.id] = await db
                .into(db.libraryLists)
                .insert(
                  LibraryListsCompanion.insert(
                    kind: ul.kind,
                    title: ul.title,
                    summary: Value(ul.summary),
                    posterSource: Value(ul.posterSource),
                    userListId: Value(ul.id),
                    createdAt: ul.createdAt,
                    updatedAt: ul.updatedAt,
                  ),
                );
          }
        }
        final itemIdByEntryKey = <String, int>{};
        for (final item in items) {
          final identity = coordsByItemId[item.id];
          if (identity != null) {
            final wk = identity.work.cloudWorkKey;
            final ek = identity.episode >= 0 ? '$wk:s${identity.season}:e${identity.episode}' : wk;
            itemIdByEntryKey[ek] = item.id;
          }
          if (item.workKey != null && item.workKey!.isNotEmpty) {
            itemIdByEntryKey[DeterministicKeys.canonicalizeWorkKey(item.workKey!)] = item.id;
          }
        }
        for (final entry in matchingListEntries) {
          final localListId = localListIdByUuid[entry.listId];
          final targetItemId = itemIdByEntryKey[DeterministicKeys.canonicalizeWorkKey(entry.entryKey)];
          if (localListId == null || targetItemId == null) continue;
          await db
              .into(db.libraryListItems)
              .insert(
                LibraryListItemsCompanion.insert(
                  listId: localListId,
                  itemId: targetItemId,
                  sortOrder: Value(entry.sortOrder),
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }
    });
  }

  /// A newly supplied TMDB id can refine a known IMDb or Bangumi match. Carry
  /// state in [UserDatabase] when the unchanged secondary id explicitly
  /// identifies the same scraped work.
  Future<void> addTmdbIdentity(LibraryItemRow previous, LibraryItemRow current) async {
    if (previous.kind != current.kind ||
        previous.tmdbId?.isNotEmpty == true ||
        current.tmdbId?.isNotEmpty != true ||
        previous.scrapedAt == null ||
        current.scrapedAt == null) {
      return;
    }
    final sameImdb = previous.imdbId != null && previous.imdbId!.isNotEmpty && previous.imdbId == current.imdbId;
    final sameBangumi =
        !sameImdb &&
        previous.bangumiId != null &&
        previous.bangumiId!.isNotEmpty &&
        previous.bangumiId == current.bangumiId;
    if (!sameImdb && !sameBangumi) return;

    final oldIdentity = WorkIdentity.resolve(
      source: WorkIdentity.localSource,
      kind: previous.kind,
      imdbId: sameImdb ? previous.imdbId : null,
      bangumiId: sameBangumi ? previous.bangumiId : null,
    );
    final newIdentity = WorkIdentity.resolve(
      source: WorkIdentity.localSource,
      kind: current.kind,
      tmdbId: current.tmdbId,
    );
    if (oldIdentity == null || newIdentity == null) return;

    final scope = await _userDb.activeScope();
    await _userDb.transaction(() async {
      final states =
          await (_userDb.select(_userDb.userWatchStates)..where(
                (t) =>
                    t.scope.equals(scope) &
                    t.source.equals(oldIdentity.source) &
                    t.kind.equals(oldIdentity.kind) &
                    t.provider.equals(oldIdentity.provider) &
                    t.externalId.equals(oldIdentity.externalId),
              ))
              .get();
      var copied = false;
      for (final state in states) {
        final key = newIdentity.stateKey(season: state.seasonNumber, episode: state.episodeNumber);
        final exists = await (_userDb.select(
          _userDb.userWatchStates,
        )..where((t) => t.scope.equals(scope) & t.stateKey.equals(key))).getSingleOrNull();
        if (exists == null) {
          await _userDb
              .into(_userDb.userWatchStates)
              .insert(state.copyWith(stateKey: key, provider: newIdentity.provider, externalId: newIdentity.externalId));
          copied = true;
        }
      }
      if (copied) {
        await _userDb.bumpProjectionRev();
      }
    });
  }

  Future<void> _project(int itemId, UserWatchStateRow state) => db
      .into(db.libraryUserStates)
      .insertOnConflictUpdate(
        LibraryUserStatesCompanion.insert(
          itemId: Value(itemId),
          positionMs: Value(state.positionMs),
          durationMs: Value(state.durationMs),
          watched: Value(state.watched),
          playCount: Value(state.playCount),
          lastPlayedAt: Value(state.lastPlayedAt),
          favorite: Value(state.favorite),
          hiddenFromContinue: Value(state.hiddenFromContinue),
          updatedAt: state.updatedAt,
        ),
      );

  Future<void> _projectStateAndAdvance({
    required String scope,
    required int rev,
    required String stateKey,
    required UserWatchStateRow saved,
    int? explicitItemId,
  }) async {
    await db.transaction(() async {
      final projectedIds = <int>{};
      if (explicitItemId != null) {
        await db
            .into(db.libraryWorkBindings)
            .insertOnConflictUpdate(
              LibraryWorkBindingsCompanion.insert(itemId: Value(explicitItemId), stateKey: stateKey),
            );
        projectedIds.add(explicitItemId);
      }
      final bindings = await (db.select(db.libraryWorkBindings)..where((t) => t.stateKey.equals(stateKey))).get();
      for (final b in bindings) {
        projectedIds.add(b.itemId);
      }
      for (final id in projectedIds) {
        await _project(id, saved);
      }
      await db.advanceProjectionWatermarkIfCaughtUp(scope, rev);
    });
  }

  /// Merges a remote watch progress row into the durable [UserWatchStates]
  /// truth by business key (even if the work is not yet cataloged locally),
  /// and projects it onto any matching local catalog items.
  Future<bool> applyRemoteProgressByKey({
    required String workKey,
    int seasonNumber = -1,
    int episodeNumber = -1,
    required int positionMs,
    int? durationMs,
    required bool watched,
    required int playCount,
    int? lastPlayedAt,
    bool? favorite,
    required bool hiddenFromContinue,
    required int updatedAt,
    String? scope,
    int? localItemId,
    bool acceptAcknowledgement = false,
  }) async {
    final canonical = DeterministicKeys.canonicalizeWorkKey(workKey);
    final identity = WorkIdentity.fromCloudWorkKey(canonical);
    if (identity == null) return false;
    final s = episodeNumber >= 0 ? (seasonNumber < 0 ? 0 : seasonNumber) : -1;
    final e = episodeNumber >= 0 ? episodeNumber : -1;
    final key = identity.stateKey(season: s, episode: e);
    final effectiveScope = scope ?? await _userDb.activeScope();

    final result = await _userDb.transaction<({bool changed, UserWatchStateRow saved, int rev})>(() async {
      final existing = await (_userDb.select(
        _userDb.userWatchStates,
      )..where((t) => t.scope.equals(effectiveScope) & t.stateKey.equals(key))).getSingleOrNull();
      final effectiveDuration = durationMs ?? existing?.durationMs;
      final effectiveFavorite = favorite ?? existing?.favorite ?? false;

      if (existing != null && !acceptAcknowledgement && existing.updatedAt > updatedAt) {
        return (changed: false, saved: existing, rev: await _userDb.projectionRev());
      }
      if (existing != null &&
          existing.positionMs == positionMs &&
          existing.durationMs == effectiveDuration &&
          existing.watched == watched &&
          existing.hiddenFromContinue == hiddenFromContinue &&
          existing.favorite == effectiveFavorite) {
        return (changed: false, saved: existing, rev: await _userDb.projectionRev());
      }

      final next = UserWatchStateRow(
        scope: effectiveScope,
        stateKey: key,
        source: identity.source,
        kind: identity.kind,
        provider: identity.provider,
        externalId: identity.externalId,
        seasonNumber: s,
        episodeNumber: e,
        positionMs: positionMs,
        durationMs: effectiveDuration,
        watched: watched,
        playCount: playCount,
        lastPlayedAt: lastPlayedAt,
        favorite: effectiveFavorite,
        hiddenFromContinue: hiddenFromContinue,
        updatedAt: updatedAt,
      );
      await _userDb.into(_userDb.userWatchStates).insertOnConflictUpdate(next);
      final rev = await _userDb.bumpProjectionRev();
      return (changed: true, saved: next, rev: rev);
    });

    final itemId = localItemId ?? await _findLocalItemIdForWork(canonical, s, e);
    if (result.changed) {
      await _projectStateAndAdvance(
        scope: effectiveScope,
        rev: result.rev,
        stateKey: key,
        saved: result.saved,
        explicitItemId: itemId,
      );
      return true;
    }

    if (itemId != null) {
      final existingUser = await (db.select(
        db.libraryUserStates,
      )..where((t) => t.itemId.equals(itemId))).getSingleOrNull();
      if (existingUser == null || !_matchesProjected(existingUser, result.saved)) {
        await db.transaction(() async {
          await db
              .into(db.libraryWorkBindings)
              .insertOnConflictUpdate(LibraryWorkBindingsCompanion.insert(itemId: Value(itemId), stateKey: key));
          await _project(itemId, result.saved);
        });
        return true;
      }
    }
    return false;
  }

  /// Merges a remote watch progress row for a known [LibraryItemRow].
  Future<bool> applyRemoteProgress({
    required LibraryItemRow item,
    required int positionMs,
    int? durationMs,
    required bool watched,
    required int playCount,
    int? lastPlayedAt,
    bool? favorite,
    required bool hiddenFromContinue,
    required int updatedAt,
    bool acceptAcknowledgement = false,
  }) async {
    final identity = await _identity(item);
    if (identity == null) {
      // Unmatched local-only item: update projection row directly.
      final existing = await (db.select(
        db.libraryUserStates,
      )..where((t) => t.itemId.equals(item.id))).getSingleOrNull();
      final effectiveDuration = durationMs ?? existing?.durationMs;
      final effectiveFavorite = favorite ?? existing?.favorite ?? false;
      if (existing != null) {
        if (!acceptAcknowledgement && existing.updatedAt > updatedAt) return false;
        if (existing.positionMs == positionMs &&
            existing.durationMs == effectiveDuration &&
            existing.watched == watched &&
            existing.hiddenFromContinue == hiddenFromContinue &&
            existing.favorite == effectiveFavorite) {
          return false;
        }
      }
      await db
          .into(db.libraryUserStates)
          .insertOnConflictUpdate(
            LibraryUserStatesCompanion(
              itemId: Value(item.id),
              positionMs: Value(positionMs),
              durationMs: effectiveDuration != null ? Value(effectiveDuration) : const Value.absent(),
              watched: Value(watched),
              playCount: Value(playCount),
              lastPlayedAt: Value(lastPlayedAt),
              favorite: Value(effectiveFavorite),
              hiddenFromContinue: Value(hiddenFromContinue),
              updatedAt: Value(updatedAt),
            ),
          );
      return true;
    }

    return applyRemoteProgressByKey(
      workKey: identity.work.cloudWorkKey,
      seasonNumber: identity.season,
      episodeNumber: identity.episode,
      positionMs: positionMs,
      durationMs: durationMs,
      watched: watched,
      playCount: playCount,
      lastPlayedAt: lastPlayedAt,
      favorite: favorite,
      hiddenFromContinue: hiddenFromContinue,
      updatedAt: updatedAt,
      localItemId: item.id,
      acceptAcknowledgement: acceptAcknowledgement,
    );
  }

  /// Merges a remote favorite flag into the durable [UserWatchStates] truth by
  /// business key and projects it onto matching catalog items.
  Future<bool> applyRemoteFavoriteByKey({
    required String workKey,
    required bool favorite,
    required int updatedAt,
    String? scope,
    int? localItemId,
  }) async {
    final canonical = DeterministicKeys.canonicalizeWorkKey(workKey);
    final identity = WorkIdentity.fromCloudWorkKey(canonical);
    if (identity == null) return false;
    final key = identity.stateKey(season: -1, episode: -1);
    final effectiveScope = scope ?? await _userDb.activeScope();

    final result = await _userDb.transaction<({bool changed, UserWatchStateRow saved, int rev})>(() async {
      final existing = await (_userDb.select(
        _userDb.userWatchStates,
      )..where((t) => t.scope.equals(effectiveScope) & t.stateKey.equals(key))).getSingleOrNull();
      if (existing != null && existing.favorite == favorite) {
        return (changed: false, saved: existing, rev: await _userDb.projectionRev());
      }
      final next = existing != null
          ? existing.copyWith(favorite: favorite, updatedAt: math.max(existing.updatedAt, updatedAt))
          : UserWatchStateRow(
              scope: effectiveScope,
              stateKey: key,
              source: identity.source,
              kind: identity.kind,
              provider: identity.provider,
              externalId: identity.externalId,
              seasonNumber: -1,
              episodeNumber: -1,
              positionMs: 0,
              watched: false,
              playCount: 0,
              favorite: favorite,
              hiddenFromContinue: false,
              updatedAt: updatedAt,
            );
      await _userDb.into(_userDb.userWatchStates).insertOnConflictUpdate(next);
      final rev = await _userDb.bumpProjectionRev();
      return (changed: true, saved: next, rev: rev);
    });

    final itemId = localItemId ?? await _findLocalItemIdForWork(canonical, -1, -1);
    if (result.changed) {
      await _projectStateAndAdvance(
        scope: effectiveScope,
        rev: result.rev,
        stateKey: key,
        saved: result.saved,
        explicitItemId: itemId,
      );
      return true;
    }
    if (itemId != null) {
      await db.transaction(() async {
        await db
            .into(db.libraryWorkBindings)
            .insertOnConflictUpdate(LibraryWorkBindingsCompanion.insert(itemId: Value(itemId), stateKey: key));
        await _project(itemId, result.saved);
      });
    }
    return false;
  }

  /// Merges a remote favorite flag for a known [LibraryItemRow].
  Future<bool> applyRemoteFavorite({
    required LibraryItemRow item,
    required bool favorite,
    required int updatedAt,
  }) async {
    final identity = await _identity(item);
    if (identity == null) {
      final existingState = await (db.select(
        db.libraryUserStates,
      )..where((s) => s.itemId.equals(item.id))).getSingleOrNull();
      if (existingState != null) {
        if (existingState.favorite == favorite) return false;
        await (db.update(
          db.libraryUserStates,
        )..where((s) => s.itemId.equals(item.id))).write(LibraryUserStatesCompanion(favorite: Value(favorite)));
      } else {
        await db
            .into(db.libraryUserStates)
            .insert(
              LibraryUserStatesCompanion(
                itemId: Value(item.id),
                favorite: Value(favorite),
                updatedAt: Value(updatedAt),
              ),
            );
      }
      return true;
    }
    return applyRemoteFavoriteByKey(
      workKey: identity.work.cloudWorkKey,
      favorite: favorite,
      updatedAt: updatedAt,
      localItemId: item.id,
    );
  }

  Future<int?> _findLocalItemIdForWork(String canonicalWorkKey, int seasonNumber, int episodeNumber) async {
    final itemKey = episodeNumber >= 0 ? '$canonicalWorkKey:s$seasonNumber:e$episodeNumber' : canonicalWorkKey;
    final direct = await (db.select(db.libraryItems)..where((t) => t.workKey.equals(itemKey))).getSingleOrNull();
    if (direct != null) return direct.id;
    if (episodeNumber >= 0) {
      final show = await (db.select(db.libraryItems)..where((t) => t.workKey.equals(canonicalWorkKey))).getSingleOrNull();
      if (show != null) {
        final ep =
            await (db.select(db.libraryItems)..where(
                  (t) =>
                      t.showId.equals(show.id) &
                      t.kind.equals(LibraryKinds.episode) &
                      t.seasonNumber.equals(seasonNumber) &
                      t.episodeNumber.equals(episodeNumber),
                ))
                .getSingleOrNull();
        if (ep != null) return ep.id;
      }
    }
    return null;
  }
}
