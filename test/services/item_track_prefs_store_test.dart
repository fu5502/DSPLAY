import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/media/media_source_info.dart';
import 'package:dsplay/services/item_track_prefs_store.dart';
import 'package:dsplay/services/online_subtitle_store.dart';
import 'package:dsplay/services/playback_initialization_types.dart';
import 'package:dsplay/services/subtitle_preference.dart';
import 'package:dsplay/mpv/mpv.dart';

void main() {
  late AppDatabase db;
  late Directory tempRoot;
  late OnlineSubtitleStore onlineStore;
  late ItemTrackPrefsStore itemStore;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tempRoot = await Directory.systemTemp.createTemp('dsplay_item_track_prefs_test_');
    onlineStore = OnlineSubtitleStore(db, rootDirResolver: () async => tempRoot);
    itemStore = ItemTrackPrefsStore(db);
  });

  tearDown(() async {
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('saves and restores primary off, embedded exact, external, and secondary selections', () async {
    await itemStore.savePrimarySubtitle(
      'local-library:10',
      const SavedSubtitleChoice.embedded(embeddedOrdinal: 1, language: 'chi', title: null, codec: 'ass'),
      mediaSourceId: '100',
    );
    await itemStore.saveSecondarySubtitle(
      'local-library:10',
      const SavedSubtitleChoice.embedded(embeddedOrdinal: 2, language: 'eng', title: 'English', codec: 'srt'),
      mediaSourceId: '100',
    );

    final loaded = await itemStore.readForItem('local-library:10', mediaSourceId: '100');
    expect(loaded, isNotNull);
    final primaryPref = loaded!.primarySubtitle!.toSubtitlePreference(
      cachedOnline: const [],
      forExoPlayer: false,
      sidecars: const [],
      mediaInfo: null,
    );
    expect(primaryPref, const SubtitlePreference.exact(SubtitleExactMatch(ordinal: 1, language: 'chi', codec: 'ass')));
    final secondaryPref = loaded.secondarySubtitle!.toSubtitlePreference(
      cachedOnline: const [],
      forExoPlayer: false,
      sidecars: const [],
      mediaInfo: null,
    );
    expect(
      secondaryPref,
      const SubtitlePreference.exact(SubtitleExactMatch(ordinal: 2, language: 'eng', title: 'English', codec: 'srt')),
    );

    // Base key fallback when mediaSourceId is omitted on read.
    final baseLoaded = await itemStore.readForItem('local-library:10');
    expect(baseLoaded?.primarySubtitle?.embeddedOrdinal, 1);

    // Setting primary to off also clears secondary.
    await itemStore.savePrimarySubtitle('local-library:10', const SavedSubtitleChoice.off(), mediaSourceId: '100');
    final afterOff = await itemStore.readForItem('local-library:10', mediaSourceId: '100');
    expect(afterOff!.primarySubtitle!.kind, SavedSubtitleKind.off);
    expect(afterOff.secondarySubtitle, isNull);
    expect(
      afterOff.primarySubtitle!.toSubtitlePreference(
        cachedOnline: const [],
        forExoPlayer: false,
        sidecars: const [],
        mediaInfo: null,
      ),
      const SubtitlePreference.off(),
    );
  });

  test('restores online subtitle and falls back cleanly when cached file is deleted', () async {
    final cached = await onlineStore.saveAndSelect(
      itemGlobalKey: 'plex:42',
      mediaSourceId: 'v1',
      provider: 'xunlei',
      remoteId: 'r1',
      title: 'CHS Online',
      language: 'zh',
      format: 'ass',
      sha256: 'e' * 64,
      contentUtf8: '[Script Info]\nTitle: Online',
    );
    await itemStore.savePrimarySubtitle(
      'plex:42',
      SavedSubtitleChoice.online(
        onlineRowId: cached.id,
        onlineSha256: cached.sha256,
        uri: cached.absPath,
        language: cached.language,
        title: cached.title,
        codec: cached.format,
      ),
      mediaSourceId: 'v1',
    );

    final pref = (await itemStore.readForItem('plex:42', mediaSourceId: 'v1'))!.primarySubtitle!.toSubtitlePreference(
      cachedOnline: await onlineStore.listForItem('plex:42', mediaSourceId: 'v1'),
      forExoPlayer: false,
      sidecars: const [],
      mediaInfo: null,
    );
    expect(pref, isA<SubtitleTrackPreference>());
    expect((pref as SubtitleTrackPreference).track.uri, cached.absPath);

    // Delete file from disk -> listForItem prunes it -> toSubtitlePreference returns null.
    await File(cached.absPath).delete();
    final afterDeletePref = (await itemStore.readForItem('plex:42', mediaSourceId: 'v1'))!.primarySubtitle!
        .toSubtitlePreference(
          cachedOnline: await onlineStore.listForItem('plex:42', mediaSourceId: 'v1'),
          forExoPlayer: false,
          sidecars: const [],
          mediaInfo: null,
        );
    expect(afterDeletePref, isNull);
  });

  test('resolves externalUri across ephemeral loopback proxy port changes', () {
    const saved = SavedSubtitleChoice.externalUri(
      uri: 'http://127.0.0.1:41001/s/tokA/episode01.chs.ass',
      language: 'zh',
      title: 'zh',
      codec: 'ass',
    );
    final newSidecar = PlaybackSubtitleSidecar(
      sourceStreamId: null,
      preload: true,
      track: SubtitleTrack.uri(
        'http://127.0.0.1:52002/s/tokB/episode01.chs.ass',
        title: 'zh',
        language: 'zh',
        codec: 'ass',
      ),
    );
    final pref = saved.toSubtitlePreference(
      cachedOnline: const [],
      forExoPlayer: false,
      sidecars: [newSidecar],
      mediaInfo: null,
    );
    expect(pref, isA<SubtitleTrackPreference>());
    expect((pref as SubtitleTrackPreference).track.uri, newSidecar.track.uri);
  });

  test('resolves sourceStream against server mediaInfo or falls back to exact ordinal offline', () {
    const saved = SavedSubtitleChoice.sourceStream(
      sourceStreamId: 77,
      embeddedOrdinal: 1,
      language: 'chi',
      title: '简体中文',
      codec: 'ass',
    );
    final info = MediaSourceInfo(
      videoUrl: '',
      audioTracks: const [],
      subtitleTracks: [
        MediaSubtitleTrack(id: 76, language: 'eng', languageCode: 'eng', selected: false, forced: false),
        MediaSubtitleTrack(
          id: 77,
          language: 'chi',
          languageCode: 'chi',
          title: '简体中文',
          codec: 'ass',
          selected: false,
          forced: false,
        ),
      ],
      chapters: const [],
    );

    final onlinePref = saved.toSubtitlePreference(
      cachedOnline: const [],
      forExoPlayer: false,
      sidecars: const [],
      mediaInfo: info,
    );
    expect(onlinePref, isA<SubtitleTrackPreference>());
    expect((onlinePref as SubtitleTrackPreference).track.id, 'source:77');

    final offlinePref = saved.toSubtitlePreference(
      cachedOnline: const [],
      forExoPlayer: false,
      sidecars: const [],
      mediaInfo: null,
    );
    expect(
      offlinePref,
      const SubtitlePreference.exact(SubtitleExactMatch(ordinal: 1, language: 'chi', title: '简体中文', codec: 'ass')),
    );
  });

  test('prunes oldest entries past maxEntries cap', () async {
    final cappedStore = ItemTrackPrefsStore(db, maxEntries: 3);
    for (var i = 1; i <= 5; i++) {
      await cappedStore.savePrimarySubtitle('local-library:$i', const SavedSubtitleChoice.off());
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(await cappedStore.readForItem('local-library:1'), isNull);
    expect(await cappedStore.readForItem('local-library:2'), isNull);
    expect(await cappedStore.readForItem('local-library:3'), isNotNull);
    expect(await cappedStore.readForItem('local-library:4'), isNotNull);
    expect(await cappedStore.readForItem('local-library:5'), isNotNull);
  });
}
