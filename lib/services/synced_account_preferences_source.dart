import 'dart:async';

import '../media/account_preferences.dart';
import '../media/account_preferences_source.dart';
import '../media/account_ref.dart';
import 'account_preferences_local_store.dart';

/// Account preferences that live on the signed-in DSplay account itself.
///
/// The self-hosted account (the server the app syncs with) is the platform the
/// user signed into, so the audio, subtitle and library preferences belong to
/// that account rather than to whichever media server happens to be mounted.
/// Storing them here has three consequences the media-server transport never
/// had:
///
/// * the page works with no media server online — sources are read from the
///   account's synced settings on this device, so an unreachable Emby cannot
///   turn the whole section into "无法访问此账户";
/// * one DSplay account edits exactly one preference set, no matter how many
///   media servers or library scopes are mounted under it;
/// * the values reach the account's other devices through the cloud
///   `app.prefs` sync, which is where [AccountPreferencesLocalStore] lives.
///
/// [capabilities] is [AccountPreferencesCapabilities.syncedAccount]: only what
/// this app applies itself. Keeping a server-only key here would store a switch
/// nothing reads.
class SyncedAccountPreferencesSource implements AccountPreferencesSource {
  SyncedAccountPreferencesSource({required this.ref, this.store = const AccountPreferencesLocalStore()});

  /// The account whose synced settings hold the values. Also the store key, so
  /// every mounted server's playback path resolves to the same preference set.
  final AccountRef ref;

  final AccountPreferencesLocalStore store;

  /// One write at a time per account, shared by every instance. The repository
  /// serializes writes per [AccountRef], but playback reaches this store
  /// through a media client's own ref (and a mounted source its `cloud-…` id)
  /// while the settings screen uses the account ref — all of those write the
  /// same synced entry. Without a lock here the later patch would start from
  /// the state before the earlier one and drop it.
  static final Map<String, Future<void>> _writeTails = {};

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.syncedAccount;

  /// The account's values: what the user wrote here, merged over "unset". A key
  /// never written reads as "no preference", exactly like a fresh server
  /// account, so the page never invents a value the user did not choose.
  @override
  Future<AccountPreferences> read() async => AccountPreferences.empty.withPatch(await store.read(ref.key));

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    final previous = _writeTails[ref.key] ?? Future<void>.value();
    final done = Completer<void>();
    _writeTails[ref.key] = done.future;
    try {
      // A failed earlier write must not block this one.
      await previous.catchError((Object _) {});
      checkCurrent?.call();
      await store.write(ref.key, patch);
      checkCurrent?.call();
      return await read();
    } finally {
      done.complete();
      if (identical(_writeTails[ref.key], done.future)) _writeTails.remove(ref.key)?.ignore();
    }
  }
}
