import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/media/account_preferences.dart';
import 'package:dsplay/media/account_ref.dart';
import 'package:dsplay/media/media_backend.dart';
import 'package:dsplay/media/media_server_user_profile.dart';
import 'package:dsplay/services/account_preferences_local_store.dart';
import 'package:dsplay/services/synced_account_preferences_source.dart';

void main() {
  final ref = AccountRef.mediaBrowser(backend: MediaBackend.jellyfin, connectionId: 'dsplay-account:acct-1');

  test('an untouched account reads every key as unset', () async {
    final source = SyncedAccountPreferencesSource(ref: ref, store: MemoryAccountPreferencesLocalStore());

    final values = await source.read();

    expect(values.preferredAudioLanguage, isNull);
    expect(values.preferredSubtitleLanguage, isNull);
    // `autoSelectAudio` is a derived getter that defaults to Plex's own true;
    // the stored field is what distinguishes "unset" here.
    expect(values.selectAudioByLanguage, isNull);
    expect(values.subtitleMode, isNull);
  });

  test('writes live in the account store and come back through read', () async {
    final store = MemoryAccountPreferencesLocalStore();
    final source = SyncedAccountPreferencesSource(ref: ref, store: store);

    final written = await source.write(
      AccountPreferencesPatch.of(AccountPreferenceKey.preferredSubtitleLanguage, 'zh'),
    );

    expect(written.preferredSubtitleLanguage, 'zh');
    expect((await source.read()).preferredSubtitleLanguage, 'zh');
    // Keyed by the account, not by a media server: another install signed into
    // the same account reads the same entry.
    expect((await store.read(ref.key)).isEmpty, isFalse);
  });

  test('a second write keeps the keys the first one stored', () async {
    final source = SyncedAccountPreferencesSource(ref: ref, store: MemoryAccountPreferencesLocalStore());
    await source.write(AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, 'jpn'));

    final updated = await source.write(AccountPreferencesPatch.of(AccountPreferenceKey.subtitleMode, SubtitlePlaybackMode.always));

    expect(updated.preferredAudioLanguage, 'jpn');
    expect(updated.subtitleMode, SubtitlePlaybackMode.always);
  });

  test('capabilities are the account set, not the backend the ref names', () {
    final jellyfin = SyncedAccountPreferencesSource(ref: ref, store: MemoryAccountPreferencesLocalStore());
    final emby = SyncedAccountPreferencesSource(
      ref: AccountRef.mediaBrowser(backend: MediaBackend.emby, connectionId: 'dsplay-account:acct-1'),
      store: MemoryAccountPreferencesLocalStore(),
    );

    expect(jellyfin.capabilities.supports(AccountPreferenceKey.preferredSubtitleLanguage), isTrue);
    expect(emby.capabilities.supports(AccountPreferenceKey.preferredSubtitleLanguage), isTrue);
    // The account applies the remember-flags itself, whichever backend the ref
    // borrows; a media server's answer would drop them for an Emby ref.
    expect(emby.capabilities.supports(AccountPreferenceKey.rememberAudioSelections), isTrue);
    // Server-only library switches have nothing to apply them here.
    expect(jellyfin.capabilities.supports(AccountPreferenceKey.displayMissingEpisodes), isFalse);
    expect(jellyfin.capabilities.supports(AccountPreferenceKey.hidePlayedInLatest), isFalse);
  });

  test('concurrent writes through separate sources keep both patches', () async {
    final store = _GatedStore();
    // The settings screen and playback each build their own source, so the
    // lock has to hold across instances, not per instance.
    final settingsScreen = SyncedAccountPreferencesSource(ref: ref, store: store);
    final playback = SyncedAccountPreferencesSource(ref: ref, store: store);

    final first = settingsScreen.write(AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, 'jpn'));
    await pumpEventQueue();
    final second = playback.write(AccountPreferencesPatch.of(AccountPreferenceKey.preferredSubtitleLanguage, 'zh'));
    await pumpEventQueue();
    store.firstWriteGate.complete();
    await Future.wait([first, second]);

    final values = await settingsScreen.read();
    expect(values.preferredAudioLanguage, 'jpn');
    expect(values.preferredSubtitleLanguage, 'zh');
  });
}

/// Holds its first write open so a second write is queued behind it.
class _GatedStore extends MemoryAccountPreferencesLocalStore {
  final firstWriteGate = Completer<void>();
  var _writes = 0;

  @override
  Future<void> write(String refKey, AccountPreferencesPatch patch) async {
    _writes++;
    if (_writes == 1) await firstWriteGate.future;
    return super.write(refKey, patch);
  }
}
