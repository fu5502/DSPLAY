import 'dart:async';

import '../media/account_preferences.dart';
import '../media/account_preferences_source.dart';
import '../media/account_ref.dart';
import '../media/media_backend.dart';
import '../utils/app_logger.dart';
import 'account_preferences_local_store.dart';

/// Thrown when an account's preferences cannot be reached: its server client is
/// offline, its Plex token has not been minted yet, or the connection is gone.
/// Distinct from a transport failure so the UI can say "unavailable" instead of
/// "request failed".
class AccountPreferencesUnavailableException implements Exception {
  const AccountPreferencesUnavailableException(this.ref);

  final AccountRef ref;

  @override
  String toString() => 'AccountPreferencesUnavailableException(${ref.key})';
}

/// The single cache of server-stored account preferences.
///
/// One instance, app-lifetime: the Account preferences screens and playback
/// ([AccountPreferencesController.activePreferences]) read the same values, or
/// a write made in settings would leave playback on the stale value until
/// restart.
///
/// No disk cache and no periodic refresh by design — these values are read when
/// a settings screen opens or a profile binds, and a stale value is worse than
/// a missing one. Failures propagate; callers decide whether to show cached
/// values read-only or an error state.
///
/// The one exception is a write the server refuses to store: that patch is
/// kept in [AccountPreferencesLocalStore] and merged over later reads, so the
/// account stays editable and playback of mounted and cloud-drive media still
/// receives the user's audio and subtitle choices.
///
/// Sources are resolved per call rather than held: a Plex Home token is minted
/// lazily by the binder and a MediaBrowser client appears only once the server
/// is online, so a snapshot taken at construction would strand the first read
/// after launch.
class AccountPreferencesRepository {
  AccountPreferencesRepository({
    required this._sourceFor,
    AccountPreferencesLocalStore? localStore,
    bool Function()? isAccountAuthoritative,
    AccountPreferencesCapabilities? Function(AccountRef)? capabilitiesOverride,
  }) : _localStore = localStore ?? const AccountPreferencesLocalStore(),
       _isAccountAuthoritative = isAccountAuthoritative ?? _never,
       _capabilitiesOverride = capabilitiesOverride ?? _noOverride;

  static bool _never() => false;

  static AccountPreferencesCapabilities? _noOverride(AccountRef _) => null;

  final Future<AccountPreferencesSource?> Function(AccountRef ref) _sourceFor;

  /// Whether the signed-in DSplay account is the store itself (self-hosted
  /// login). Then a write is *supposed* to live in the account's synced
  /// settings — the same place [AccountPreferencesLocalStore] writes — so the
  /// "the server stored it, drop the local copy" cleanup below would delete
  /// exactly what the user just saved, and every value must count as stored.
  final bool Function() _isAccountAuthoritative;

  /// What the account can store when it is the store itself. The generic
  /// per-backend sets describe a media server; on a self-hosted account the
  /// rows are the ones this app applies, so the server-only switches have to
  /// disappear with their transport. Null keeps the per-backend answer.
  final AccountPreferencesCapabilities? Function(AccountRef) _capabilitiesOverride;

  /// Where a write goes when the server answers but does not keep it.
  final AccountPreferencesLocalStore _localStore;

  final Map<AccountRef, AccountPreferences> _cache = {};
  final Map<AccountRef, ({Object token, Future<AccountPreferences> future})> _inFlight = {};
  // Account lifetimes change only on invalidation, not on successful writes.
  // Queued writers retain the lifetime captured before waiting.
  final Map<AccountRef, Object> _revisions = {};
  // Keep live tails across invalidation so replacement identities cannot
  // overlap a write that has already reached the server.
  final Map<AccountRef, Future<void>> _writeTails = {};
  final Set<AccountRef> _unreachable = {};
  // Accounts whose latest write the server answered but did not keep. Their
  // values live in the local store; every write still asks the server first, so
  // a server that gains a writable endpoint is picked up without a restart.
  final Set<AccountRef> _localOnly = {};
  final StreamController<AccountRef> _changes = StreamController<AccountRef>.broadcast();
  bool _disposed = false;

  /// Emits the account whose cached values just changed (load, write, or
  /// invalidation).
  Stream<AccountRef> get changes => _changes.stream;

  /// Last known values for [ref], or null when never loaded.
  AccountPreferences? cached(AccountRef ref) => _cache[ref];

  /// What [ref] can store. On a self-hosted account [capabilitiesOverride]
  /// answers (whatever the account's own settings hold); otherwise a pure
  /// function of the backend, so UI can build its rows before the first
  /// request resolves.
  AccountPreferencesCapabilities capabilitiesFor(AccountRef ref) {
    return _capabilitiesOverride(ref) ?? switch (ref.backend) {
      MediaBackend.jellyfin => AccountPreferencesCapabilities.jellyfin,
      MediaBackend.emby => AccountPreferencesCapabilities.emby,
      MediaBackend.plex => AccountPreferencesCapabilities.plex,
    };
  }

  /// Last known reachability of [ref] — false once a read failed to resolve a
  /// source. Optimistic before the first attempt; the authoritative answer is
  /// whether [load] completes.
  bool isAvailable(AccountRef ref) => !_unreachable.contains(ref);

  /// Whether the value the account currently reports still lives on the media
  /// server. False while the latest write is kept only in
  /// [AccountPreferencesLocalStore]: playback uses it, but server-side
  /// behaviour the backend would have to apply (remembering track selections)
  /// must not be promised.
  bool isStoredOnServer(AccountRef ref) => !_localOnly.contains(ref);

  /// Whether [key] for [ref] exists only in [AccountPreferencesLocalStore].
  /// Survives restarts, unlike [isStoredOnServer]: the server does not know
  /// this value, so behaviour it would have to apply cannot be promised.
  ///
  /// Never true on a self-hosted account: the store there *is* the account's
  /// server-side settings, not an override the server is unaware of.
  Future<bool> hasLocalOverride(AccountRef ref, AccountPreferenceKey key) async {
    if (_isAccountAuthoritative()) return false;
    return (await _localStore.read(ref.key)).contains(key);
  }

  /// Read [ref]'s preferences, serving the cache unless [forceRefresh].
  ///
  /// Concurrent calls for the same account share one request — the detail
  /// screen and a profile bind routinely land together.
  Future<AccountPreferences> load(AccountRef ref, {bool forceRefresh = false}) {
    final cachedValue = _cache[ref];
    if (!forceRefresh && cachedValue != null) return Future.value(cachedValue);

    final pending = _inFlight[ref];
    if (pending != null) return pending.future;

    final revision = _revisions.putIfAbsent(ref, Object.new);
    final token = Object();
    final future = _read(ref, revision, token);
    _inFlight[ref] = (token: token, future: future);
    return future.whenComplete(() {
      if (identical(_inFlight[ref]?.token, token)) _inFlight.remove(ref);
    });
  }

  Future<AccountPreferences> _read(AccountRef ref, Object revision, Object token) async {
    // Start the overlay read alongside the account lookup: the lookup has to
    // reach `sourceFor` before this future suspends, or a write queued right
    // after a load could acquire the source first.
    //
    // On a self-hosted account the source *is* the synced store, so merging the
    // overlay would read the same values twice — and could resurrect a stale
    // copy written before sign-in. Nothing is merged there.
    final authoritative = _isAccountAuthoritative();
    final overlayFuture = authoritative
        ? Future<AccountPreferencesPatch>.value(AccountPreferencesPatch(const {}))
        : _localPatch(ref);
    AccountPreferences prefs;
    try {
      final source = await _requireSource(ref, revision, readToken: token);
      final read = await source.read();
      final overlay = await overlayFuture;
      prefs = overlay.isEmpty ? read : read.withPatch(overlay);
    } on AccountPreferencesUnavailableException {
      final overlay = await overlayFuture;
      // The server is offline, but what the user set here still drives
      // playback on this device. The last full snapshot keeps the keys the
      // user never overrode from reading as "unset".
      if (overlay.isEmpty) rethrow;
      prefs = (_cache[ref] ?? AccountPreferences.empty).withPatch(overlay);
    }
    if (!_isCurrent(ref, revision) || !identical(_inFlight[ref]?.token, token)) return prefs;
    _cache[ref] = prefs;
    _emit(ref);
    return prefs;
  }

  /// Patch the user wrote for [ref] while the server could not keep it. Read
  /// fresh every time: the settings service may not have been initialised yet
  /// when the first bind happens, and these values can also arrive from the
  /// account's synced settings on another device.
  Future<AccountPreferencesPatch> _localPatch(AccountRef ref) => _localStore.read(ref.key);

  /// Apply [patch] to [ref] and cache the authoritative result.
  ///
  /// Unsupported keys and values fail before any backend writes. Callers may
  /// additionally fence the request to a captured profile/account identity.
  /// Writes serialize per account before resolving a source: MediaBrowser
  /// replaces its full Configuration, so concurrent read/merge/write cycles
  /// would otherwise lose unrelated changes.
  Future<AccountPreferences> update(
    AccountRef ref,
    AccountPreferencesPatch patch, {
    void Function()? checkCurrent,
  }) async {
    capabilitiesFor(ref).validate(patch);
    final revision = _revisions.putIfAbsent(ref, Object.new);
    void guard() {
      checkCurrent?.call();
      if (!_isCurrent(ref, revision)) throw AccountPreferencesUnavailableException(ref);
    }

    guard();
    final previous = _writeTails[ref];
    final completion = Completer<void>();
    _writeTails[ref] = completion.future;
    try {
      if (previous != null) await previous;
      guard();
      if (patch.isEmpty) {
        final prefs = await load(ref);
        guard();
        return prefs;
      }
      final source = await _requireSource(ref, revision);
      guard();
      source.capabilities.validate(patch);
      final AccountPreferences updated;
      try {
        updated = await source.write(patch, checkCurrent: guard);
      } on AccountPreferencesNotStoredException {
        // The route answered with something other than this API. Keep the
        // choice on this account's synced settings instead of disabling it.
        // The next write asks the server again, so a server that gains a
        // writable endpoint is picked up without a restart.
        return await _applyLocally(ref, patch, revision, guard, base: _cache[ref] ?? await _readBaseline(source));
      }
      guard();
      _localOnly.remove(ref);
      // On a self-hosted account the write just landed in the store itself;
      // removing "the local copy" would erase the value it stored.
      if (!_isAccountAuthoritative()) await _dropLocalOverrides(ref, patch);
      // Reads are allowed during a write. Revoke only their publication
      // ownership, leaving the account lifetime valid for queued writers.
      _inFlight.remove(ref);
      _cache[ref] = updated;
      _emit(ref);
      return updated;
    } finally {
      completion.complete();
      if (identical(_writeTails[ref], completion.future)) {
        unawaited(_writeTails.remove(ref));
      }
    }
  }

  /// The server stored [patch] itself, so its local copies are dropped: left
  /// in place they would shadow every later server-side change to those keys.
  Future<void> _dropLocalOverrides(AccountRef ref, AccountPreferencesPatch patch) async {
    try {
      await _localStore.remove(ref.key, patch.keys);
    } on Exception catch (error, stackTrace) {
      appLogger.w('Could not drop account preference overrides', error: error, stackTrace: stackTrace);
    }
  }

  /// The server's own values, for a local fallback that has no cached base to
  /// merge into. Best effort: a failed read still leaves the overlay usable.
  Future<AccountPreferences?> _readBaseline(AccountPreferencesSource source) async {
    try {
      return await source.read();
    } on Exception {
      return null;
    }
  }

  /// Persist [patch] for [ref] locally and publish the merged result, so the
  /// edit reaches playback exactly like a server-stored value.
  Future<AccountPreferences> _applyLocally(
    AccountRef ref,
    AccountPreferencesPatch patch,
    Object revision,
    void Function() guard, {
    AccountPreferences? base,
  }) async {
    guard();
    _localOnly.add(ref);
    await _localStore.write(ref.key, patch);
    guard();
    // Withdraw a read that started before this write, exactly like the server
    // path: its pre-write snapshot must not replace the merged cache.
    _inFlight.remove(ref);
    final merged = (base ?? _cache[ref] ?? AccountPreferences.empty).withPatch(patch);
    _cache[ref] = merged;
    _emit(ref);
    return merged;
  }

  /// Drop [ref]'s cached values, e.g. after the account's token is re-minted.
  void invalidate(AccountRef ref) {
    final hadState = _revisions.remove(ref) != null;
    _inFlight.remove(ref);
    _unreachable.remove(ref);
    _localOnly.remove(ref);
    _cache.remove(ref);
    if (hadState) _emit(ref);
  }

  /// Drop everything. Called on profile switch and sign-out so one user's
  /// preferences never answer for another.
  void clear() {
    final refs = _revisions.keys.toList();
    _revisions.clear();
    _inFlight.clear();
    _unreachable.clear();
    _localOnly.clear();
    _cache.clear();
    for (final ref in refs) {
      _emit(ref);
    }
  }

  bool _isCurrent(AccountRef ref, Object revision) => !_disposed && identical(_revisions[ref], revision);

  Future<AccountPreferencesSource> _requireSource(AccountRef ref, Object revision, {Object? readToken}) async {
    final source = await _sourceFor(ref);
    final current = _isCurrent(ref, revision) && (readToken == null || identical(_inFlight[ref]?.token, readToken));
    if (source == null) {
      if (current) _unreachable.add(ref);
      throw AccountPreferencesUnavailableException(ref);
    }
    if (current) _unreachable.remove(ref);
    return source;
  }

  void _emit(AccountRef ref) {
    if (_disposed || _changes.isClosed) return;
    _changes.add(ref);
  }

  void dispose() {
    _disposed = true;
    _cache.clear();
    _inFlight.clear();
    _revisions.clear();
    _unreachable.clear();
    _localOnly.clear();
    _changes.close();
  }
}
