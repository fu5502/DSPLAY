import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/media/account_preferences.dart';
import 'package:dsplay/media/account_preferences_source.dart';
import 'package:dsplay/media/account_ref.dart';
import 'package:dsplay/media/media_backend.dart';
import 'package:dsplay/models/jellyfin/jellyfin_account_preferences.dart';
import 'package:dsplay/services/account_preferences_local_store.dart';
import 'package:dsplay/services/account_preferences_repository.dart';

void main() {
  const ref = AccountRef.plex(accountConnectionId: 'parent', homeUserUuid: 'home');
  const oldPreferences = AccountPreferences(preferredAudioLanguage: 'jpn');
  const currentPreferences = AccountPreferences(preferredAudioLanguage: 'fra');

  test('a mixed supported and unsupported patch fails before any account request', () async {
    final source = _PendingSource();
    final repository = AccountPreferencesRepository(sourceFor: (_) async => source);
    addTearDown(repository.dispose);
    await expectLater(
      repository.update(
        ref,
        AccountPreferencesPatch({
          AccountPreferenceKey.autoSelectAudio: false,
          AccountPreferenceKey.hidePlayedInLatest: true,
        }),
      ),
      throwsA(isA<UnsupportedError>()),
    );
    expect(source.written, isNull);
    expect(repository.cached(ref), isNull);
  });

  test('only language preferences accept null as no preference', () {
    expect(() => AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, null), throwsArgumentError);
    final patch = AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, null);
    expect(patch.contains(AccountPreferenceKey.preferredAudioLanguage), isTrue);
    expect(patch.languageAt(AccountPreferenceKey.preferredAudioLanguage), isNull);
  });

  test('a write the server does not store stays on the account instead of disabling it', () async {
    final source = _NotStoringSource();
    final localStore = MemoryAccountPreferencesLocalStore();
    final repository = AccountPreferencesRepository(sourceFor: (_) async => source, localStore: localStore);
    addTearDown(repository.dispose);
    final changes = <AccountRef>[];
    repository.changes.listen(changes.add);
    await repository.load(ref);

    final updated = await repository.update(
      ref,
      AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false),
    );
    await pumpEventQueue();

    expect(updated.autoSelectAudio, isFalse);
    expect(repository.cached(ref)?.autoSelectAudio, isFalse);
    expect(repository.isStoredOnServer(ref), isFalse, reason: 'the value lives on this account, not the server');
    expect(changes, contains(ref));

    // Another device reading the account's synced settings gets the same view.
    final elsewhere = AccountPreferencesRepository(sourceFor: (_) async => source, localStore: localStore);
    addTearDown(elsewhere.dispose);
    expect((await elsewhere.load(ref)).autoSelectAudio, isFalse);
  });

  test('a local fallback patch layers over the server values and keeps an explicit clear', () async {
    final source = _NotStoringSource(
      const AccountPreferences(
        preferredAudioLanguage: 'jpn',
        selectAudioByLanguage: true,
        preferredSubtitleLanguage: 'eng',
      ),
    );
    final repository = AccountPreferencesRepository(
      sourceFor: (_) async => source,
      localStore: MemoryAccountPreferencesLocalStore(),
    );
    addTearDown(repository.dispose);
    await repository.load(ref);

    await repository.update(
      ref,
      AccountPreferencesPatch({
        AccountPreferenceKey.autoSelectAudio: false,
        AccountPreferenceKey.preferredSubtitleLanguage: null,
      }),
    );

    final prefs = await repository.load(ref, forceRefresh: true);
    expect(prefs.defaultAudioLanguage, 'jpn');
    expect(prefs.autoSelectAudio, isFalse);
    expect(prefs.preferredSubtitleLanguage, isNull);
  });

  test('local fallback values reach playback while the account is offline', () async {
    final source = _NotStoringSource();
    var online = true;
    final repository = AccountPreferencesRepository(
      sourceFor: (_) async => online ? source : null,
      localStore: MemoryAccountPreferencesLocalStore(),
    );
    addTearDown(repository.dispose);
    await repository.load(ref);
    await repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.preferredSubtitleLanguage, 'ja'));

    online = false;
    repository.invalidate(ref);
    final offline = await repository.load(ref, forceRefresh: true);

    expect(offline.preferredSubtitleLanguage, 'ja');
    expect(repository.isAvailable(ref), isFalse);
  });

  test('a value the server starts storing stops shadowing it', () async {
    final source = _OnceNotStoringSource();
    final repository = AccountPreferencesRepository(
      sourceFor: (_) async => source,
      localStore: MemoryAccountPreferencesLocalStore(),
    );
    addTearDown(repository.dispose);
    await repository.load(ref);

    await repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false));
    expect(await repository.hasLocalOverride(ref, AccountPreferenceKey.autoSelectAudio), isTrue);
    expect(repository.isStoredOnServer(ref), isFalse);

    // The server accepts the next write, so the local copy must go.
    await repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, true));
    expect(await repository.hasLocalOverride(ref, AccountPreferenceKey.autoSelectAudio), isFalse);
    expect(repository.isStoredOnServer(ref), isTrue);
    expect(repository.cached(ref)?.autoSelectAudio, isTrue);
  });

  test('a read started before a local fallback write cannot replace its result', () async {
    final source = _StaleReadSource();
    final repository = AccountPreferencesRepository(
      sourceFor: (_) async => source,
      localStore: MemoryAccountPreferencesLocalStore(),
    );
    addTearDown(repository.dispose);

    final first = repository.load(ref);
    await pumpEventQueue();
    source.reads.single.complete(oldPreferences);
    await first;
    expect(repository.cached(ref)?.defaultAudioLanguage, 'jpn');

    // A refresh is in flight when the user flips a switch the server will not
    // store. Its pre-write snapshot must not land on top of the merged value.
    final staleRead = repository.load(ref, forceRefresh: true);
    await pumpEventQueue();
    await repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false));
    expect(repository.cached(ref)?.autoSelectAudio, isFalse);

    source.reads.last.complete(currentPreferences);
    await staleRead;
    expect(repository.cached(ref)?.autoSelectAudio, isFalse);
    expect(repository.cached(ref)?.defaultAudioLanguage, 'jpn');
  });

  test('a read started during a write cannot replace its authoritative cache result', () async {
    final source = _PendingSource();
    final repository = AccountPreferencesRepository(sourceFor: (_) async => source);
    addTearDown(repository.dispose);
    final update = repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false));
    await source.writeStarted.future;
    final staleRead = repository.load(ref);
    await source.readStarted.future;
    source.writeResult.complete(currentPreferences);
    await update;
    source.readResult.complete(oldPreferences);
    await staleRead;
    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
  });

  test('concurrent account updates preserve disjoint full-configuration changes', () async {
    const account = AccountRef.mediaBrowser(backend: MediaBackend.jellyfin, connectionId: 'server/user');
    final source = _ConfigurationSource();
    final sourceGate = Completer<AccountPreferencesSource?>();
    var sourceLookups = 0;
    final repository = AccountPreferencesRepository(
      sourceFor: (_) {
        sourceLookups++;
        return sourceGate.future;
      },
    );
    addTearDown(repository.dispose);

    final first = repository.update(account, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, true));
    final second = repository.update(
      account,
      AccountPreferencesPatch.of(AccountPreferenceKey.hidePlayedInLatest, true),
    );
    final updates = Future.wait([first, second]);
    await pumpEventQueue();
    expect(sourceLookups, 1);
    sourceGate.complete(source);
    await source.firstReadStarted.future;
    await pumpEventQueue();
    expect(sourceLookups, 1);
    source.firstWriteGate.complete();
    await updates;

    expect(source.configuration, {
      'PlayDefaultAudioTrack': false,
      'HidePlayedInLatest': true,
      'OrderedViews': ['movies', 'shows'],
    });
    final cached = repository.cached(account)!;
    expect(cached.autoSelectAudio, isTrue);
    expect(cached.hidePlayedInLatest, isTrue);
    expect(sourceLookups, 2);
  });

  test('a failed source lookup releases the next queued writer', () async {
    final sourceGate = Completer<AccountPreferencesSource?>();
    final current = _PendingSource();
    var sourceLookups = 0;
    final repository = AccountPreferencesRepository(
      sourceFor: (_) {
        sourceLookups++;
        return sourceLookups == 1 ? sourceGate.future : Future.value(current);
      },
    );
    addTearDown(repository.dispose);

    final failed = repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false));
    final rejected = expectLater(failed, throwsStateError);
    final next = repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, 'fr'));
    sourceGate.completeError(StateError('source lookup failed'));
    await rejected;
    await current.writeStarted.future;
    current.writeResult.complete(currentPreferences);
    await next;

    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
  });

  for (final action in ['invalidate', 'clear', 'dispose']) {
    test('$action revokes queued writers without overlapping the replacement account', () async {
      final old = _PendingSource();
      final current = _PendingSource();
      AccountPreferencesSource source = old;
      var sourceLookups = 0;
      final repository = AccountPreferencesRepository(
        sourceFor: (_) async {
          sourceLookups++;
          return source;
        },
      );
      if (action != 'dispose') addTearDown(repository.dispose);

      final first = repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false));
      final firstRejected = expectLater(first, throwsA(isA<AccountPreferencesUnavailableException>()));
      await old.writeStarted.future;
      final queued = repository.update(
        ref,
        AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, 'ja'),
      );
      final queuedRejected = expectLater(queued, throwsA(isA<AccountPreferencesUnavailableException>()));

      switch (action) {
        case 'invalidate':
          repository.invalidate(ref);
        case 'clear':
          repository.clear();
        case 'dispose':
          repository.dispose();
      }
      source = current;
      final replacement = action == 'dispose'
          ? null
          : repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, 'fr'));
      await pumpEventQueue();
      expect(sourceLookups, 1);
      expect(current.written, isNull);

      old.writeResult.complete(oldPreferences);
      await firstRejected;
      await queuedRejected;
      if (replacement != null) {
        await current.writeStarted.future;
        current.writeResult.complete(currentPreferences);
        await replacement;
        expect(current.written?.languageAt(AccountPreferenceKey.preferredAudioLanguage), 'fr');
        expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
        expect(sourceLookups, 2);
      } else {
        expect(repository.cached(ref), isNull);
        expect(sourceLookups, 1);
      }
    });
  }

  test('concurrent reads still share a source read', () async {
    final source = _PendingSource();
    final repository = AccountPreferencesRepository(sourceFor: (_) async => source);
    addTearDown(repository.dispose);

    final reads = Future.wait([repository.load(ref), repository.load(ref)]);
    await source.readStarted.future;
    source.readResult.complete(currentPreferences);
    expect(await reads, [currentPreferences, currentPreferences]);
    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
  });

  test('a source lookup detached by a successful write cannot mark the account unavailable', () async {
    final sourceGate = Completer<AccountPreferencesSource?>();
    final current = _PendingSource();
    var sourceLookups = 0;
    final repository = AccountPreferencesRepository(
      sourceFor: (_) {
        sourceLookups++;
        return sourceLookups == 1 ? sourceGate.future : Future.value(current);
      },
    );
    addTearDown(repository.dispose);

    final staleRead = repository.load(ref);
    final rejected = expectLater(staleRead, throwsA(isA<AccountPreferencesUnavailableException>()));
    final update = repository.update(ref, AccountPreferencesPatch.of(AccountPreferenceKey.autoSelectAudio, false));
    await current.writeStarted.future;
    current.writeResult.complete(currentPreferences);
    await update;
    sourceGate.complete(null);
    await rejected;

    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
    expect(repository.isAvailable(ref), isTrue);
  });

  test('clear detaches a pending read and its completion cannot replace the new scope', () async {
    final old = _PendingSource();
    final current = _PendingSource();
    AccountPreferencesSource source = old;
    final repository = AccountPreferencesRepository(sourceFor: (_) async => source);
    addTearDown(repository.dispose);
    final changes = <AccountRef>[];
    repository.changes.listen(changes.add);

    final oldLoad = repository.load(ref);
    await old.readStarted.future;
    repository.clear();
    source = current;
    final currentLoad = repository.load(ref);
    await current.readStarted.future;
    current.readResult.complete(currentPreferences);
    await currentLoad;
    await pumpEventQueue();
    changes.clear();

    old.readResult.complete(oldPreferences);
    expect((await oldLoad).defaultAudioLanguage, 'jpn');
    await pumpEventQueue();
    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
    expect(changes, isEmpty);
  });

  test('invalidate fences source acquisition and does not deduplicate the replacement token read', () async {
    final sourceGate = Completer<AccountPreferencesSource?>();
    final old = _PendingSource();
    final current = _PendingSource();
    var first = true;
    final repository = AccountPreferencesRepository(
      sourceFor: (_) {
        if (first) {
          first = false;
          return sourceGate.future;
        }
        return Future.value(current);
      },
    );
    addTearDown(repository.dispose);

    final oldLoad = repository.load(ref);
    repository.invalidate(ref);
    final currentLoad = repository.load(ref);
    await current.readStarted.future;
    current.readResult.complete(currentPreferences);
    await currentLoad;
    sourceGate.complete(old);
    await old.readStarted.future;
    old.readResult.complete(oldPreferences);
    await oldLoad;

    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
    expect(repository.isAvailable(ref), isTrue);
  });

  for (final clearAll in [false, true]) {
    test(
      '${clearAll ? 'clear' : 'invalidate'} lets a started write finish only against its original account',
      () async {
        final old = _PendingSource();
        final current = _PendingSource();
        AccountPreferencesSource source = old;
        final repository = AccountPreferencesRepository(sourceFor: (_) async => source);
        addTearDown(repository.dispose);

        final write = repository.update(
          ref,
          AccountPreferencesPatch.of(AccountPreferenceKey.preferredAudioLanguage, 'ja'),
        );
        final rejected = expectLater(write, throwsA(isA<AccountPreferencesUnavailableException>()));
        await old.writeStarted.future;
        if (clearAll) {
          repository.clear();
        } else {
          repository.invalidate(ref);
        }
        source = current;
        final currentLoad = repository.load(ref);
        await current.readStarted.future;
        current.readResult.complete(currentPreferences);
        await currentLoad;
        old.writeResult.complete(oldPreferences);
        await rejected;

        expect(old.written?.languageAt(AccountPreferenceKey.preferredAudioLanguage), 'ja');
        expect(current.written, isNull);
        expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
      },
    );
  }

  test('a revoked source lookup cannot mark a successfully reloaded account unavailable', () async {
    final sourceGate = Completer<AccountPreferencesSource?>();
    final current = _PendingSource();
    var first = true;
    final repository = AccountPreferencesRepository(
      sourceFor: (_) {
        if (first) {
          first = false;
          return sourceGate.future;
        }
        return Future.value(current);
      },
    );
    addTearDown(repository.dispose);
    final oldLoad = repository.load(ref);
    final rejected = expectLater(oldLoad, throwsA(isA<AccountPreferencesUnavailableException>()));
    repository.clear();
    final currentLoad = repository.load(ref);
    await current.readStarted.future;
    current.readResult.complete(currentPreferences);
    await currentLoad;
    sourceGate.complete(null);
    await rejected;

    expect(repository.cached(ref)?.defaultAudioLanguage, 'fra');
    expect(repository.isAvailable(ref), isTrue);
  });

  group('an account that is the store itself', () {
    const accountRef = AccountRef.mediaBrowser(
      backend: MediaBackend.jellyfin,
      connectionId: 'dsplay-account:scope',
    );
    late MemoryAccountPreferencesLocalStore store;

    setUp(() => store = MemoryAccountPreferencesLocalStore());

    AccountPreferencesRepository build() {
      final repository = AccountPreferencesRepository(
        sourceFor: (_) async => _StoreBackedSource(store, accountRef),
        localStore: store,
        isAccountAuthoritative: () => true,
        capabilitiesOverride: (_) => AccountPreferencesCapabilities.syncedAccount,
      );
      addTearDown(repository.dispose);
      return repository;
    }

    test('a write through the account is kept, not dropped as a local override', () async {
      final repository = build();
      await repository.load(accountRef);

      final updated = await repository.update(
        accountRef,
        AccountPreferencesPatch.of(AccountPreferenceKey.preferredSubtitleLanguage, 'zh'),
      );

      expect(updated.preferredSubtitleLanguage, 'zh');
      // The synced settings are the account's own store here; deleting the
      // "override" would erase what the write just stored.
      expect((await store.read(accountRef.key)).contains(AccountPreferenceKey.preferredSubtitleLanguage), isTrue);
      expect((await repository.load(accountRef, forceRefresh: true)).preferredSubtitleLanguage, 'zh');
      expect(repository.isStoredOnServer(accountRef), isTrue);
    });

    test('the page offers the account set, so server-only switches are rejected', () async {
      final repository = build();

      expect(repository.capabilitiesFor(accountRef), same(AccountPreferencesCapabilities.syncedAccount));
      await expectLater(
        repository.update(accountRef, AccountPreferencesPatch.of(AccountPreferenceKey.hidePlayedInLatest, true)),
        throwsA(isA<UnsupportedError>()),
      );
      expect(await store.read(accountRef.key), isEmpty);
    });
  });
}

class _NotStoringSource extends AccountPreferencesSource {
  _NotStoringSource([this.preferences = AccountPreferences.empty]);

  final AccountPreferences preferences;

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.plex;

  @override
  Future<AccountPreferences> read() async => preferences;

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    checkCurrent?.call();
    throw AccountPreferencesNotStoredException(patch.keys.toSet());
  }
}

class _OnceNotStoringSource extends AccountPreferencesSource {
  AccountPreferences values = AccountPreferences.empty;
  var _rejected = false;

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.plex;

  @override
  Future<AccountPreferences> read() async => values;

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    checkCurrent?.call();
    if (!_rejected) {
      _rejected = true;
      throw AccountPreferencesNotStoredException(patch.keys.toSet());
    }
    values = values.withPatch(patch);
    return values;
  }
}

class _StaleReadSource extends AccountPreferencesSource {
  final List<Completer<AccountPreferences>> reads = [];

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.plex;

  @override
  Future<AccountPreferences> read() {
    final completer = Completer<AccountPreferences>();
    reads.add(completer);
    return completer.future;
  }

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    checkCurrent?.call();
    throw AccountPreferencesNotStoredException(patch.keys.toSet());
  }
}

class _PendingSource extends AccountPreferencesSource {
  final readStarted = Completer<void>();
  final writeStarted = Completer<void>();
  final readResult = Completer<AccountPreferences>();
  final writeResult = Completer<AccountPreferences>();
  AccountPreferencesPatch? written;

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.plex;

  @override
  Future<AccountPreferences> read() {
    readStarted.complete();
    return readResult.future;
  }

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) {
    checkCurrent?.call();
    written = patch;
    writeStarted.complete();
    return writeResult.future;
  }
}

class _StoreBackedSource extends AccountPreferencesSource {
  _StoreBackedSource(this.store, this.ref);

  final MemoryAccountPreferencesLocalStore store;
  final AccountRef ref;

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.syncedAccount;

  @override
  Future<AccountPreferences> read() async => AccountPreferences.empty.withPatch(await store.read(ref.key));

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    checkCurrent?.call();
    await store.write(ref.key, patch);
    checkCurrent?.call();
    return read();
  }
}

class _ConfigurationSource extends AccountPreferencesSource {
  Map<String, dynamic> configuration = {
    'PlayDefaultAudioTrack': true,
    'HidePlayedInLatest': false,
    'OrderedViews': ['movies', 'shows'],
  };
  final firstReadStarted = Completer<void>();
  final firstWriteGate = Completer<void>();

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.jellyfin;

  @override
  Future<AccountPreferences> read() async => JellyfinAccountPreferences.fromConfiguration(configuration);

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    // A MediaBrowser POST replaces the entire Configuration from a fresh
    // read. Delay the first POST so an overlapping write would lose a key.
    final merged = JellyfinAccountPreferences.mergePatch(configuration, patch);
    if (!firstReadStarted.isCompleted) {
      firstReadStarted.complete();
      await firstWriteGate.future;
    }
    checkCurrent?.call();
    configuration = merged;
    return read();
  }
}
