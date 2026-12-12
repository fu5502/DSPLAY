import 'account_preferences.dart';
import 'account_ref.dart';

/// Thrown when a write completed without the server actually storing the
/// change: the request answered successfully, but the authoritative re-read
/// still returns the previous value.
///
/// Some Jellyfin-compatible servers (for example NAS media centres that expose
/// only part of the MediaBrowser API) answer unknown `POST` routes with their
/// web UI and a 200 status. Without this check the UI would show the picked
/// value, quietly reload the old one, and look as if the row were "stuck".
class AccountPreferencesNotStoredException implements Exception {
  const AccountPreferencesNotStoredException(this.keys);

  /// The patched keys the server did not keep.
  final Set<AccountPreferenceKey> keys;

  @override
  String toString() =>
      'AccountPreferencesNotStoredException(${keys.map((key) => key.name).join(',')})';
}

/// Read/write access to one account's server-stored preferences.
///
/// One instance per [AccountRef]; implementations own the wire mapping and are
/// created by the repository, never by UI. Both current implementations
/// (`MediaBrowserAccountPreferencesSource`, `PlexAccountPreferencesSource`)
/// throw the canonical [MediaServerException] hierarchy on failure — callers
/// must not flatten those into strings.
abstract class AccountPreferencesSource {
  /// What this backend can store. UI hides unsupported rows.
  AccountPreferencesCapabilities get capabilities;

  /// Fetch the authoritative current values.
  Future<AccountPreferences> read();

  /// Apply [patch] and return the account's state afterwards.
  ///
  /// Implementations must send only what [patch] names — Jellyfin by merging it
  /// into a freshly read `Configuration` before its whole-object POST, Plex by
  /// putting exactly those keys in the query string. Writing a key the
  /// backend does not support is a programming error; the repository validates
  /// against [capabilities] first. Recheck [checkCurrent] before every commit.
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent});
}
