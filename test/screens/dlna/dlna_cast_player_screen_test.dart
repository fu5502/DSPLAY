import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/mpv/mpv.dart';
import 'package:dsplay/screens/dlna/dlna_cast_player_screen.dart';
import 'package:dsplay/services/dlna/dlna_receiver_service.dart';
import 'package:dsplay/services/dlna/dlna_xml.dart';
import 'package:dsplay/services/settings_service.dart';
import 'package:dsplay/theme/mono_theme.dart';

import '../../test_helpers/prefs.dart';

class _FakePlayer extends Fake implements Player {
  _FakePlayer({required this.useExoPlayer, required this.onOpen});

  final bool useExoPlayer;
  final Future<void> Function(_FakePlayer player, Media media) onOpen;

  final StreamController<bool> playingController = StreamController<bool>.broadcast();
  final StreamController<bool> completedController = StreamController<bool>.broadcast();
  final StreamController<bool> bufferingController = StreamController<bool>.broadcast();
  final StreamController<Duration> positionController = StreamController<Duration>.broadcast();
  final StreamController<Duration> durationController = StreamController<Duration>.broadcast();
  final StreamController<PlayerError> errorController = StreamController<PlayerError>.broadcast();
  final StreamController<void> playbackRestartController = StreamController<void>.broadcast();

  PlayerState _state = const PlayerState();
  @override
  bool disposed = false;
  final Map<String, String> properties = {};
  final List<bool> visibilityHistory = [];

  @override
  PlayerState get state => _state;

  @override
  late final PlayerStreams streams = PlayerStreams(
    playing: playingController.stream,
    completed: completedController.stream,
    buffering: bufferingController.stream,
    position: positionController.stream,
    duration: durationController.stream,
    seekable: const Stream<bool>.empty(),
    buffer: const Stream<Duration>.empty(),
    volume: const Stream<double>.empty(),
    rate: const Stream<double>.empty(),
    tracks: const Stream<Tracks>.empty(),
    track: const Stream<TrackSelection>.empty(),
    log: const Stream<PlayerLog>.empty(),
    error: errorController.stream,
    audioDevice: const Stream<AudioDevice>.empty(),
    audioDevices: const Stream<List<AudioDevice>>.empty(),
    bufferRanges: const Stream<List<BufferRange>>.empty(),
    playbackRestart: playbackRestartController.stream,
    backendSwitched: const Stream<void>.empty(),
  );

  void emitError(String message) {
    if (!errorController.isClosed) {
      errorController.add(PlayerError(message));
    }
  }

  void emitPlaying({bool hasRenderedFrame = true}) {
    _state = _state.copyWith(playing: true, completed: false, buffering: false, hasRenderedFrame: hasRenderedFrame);
    if (!playingController.isClosed) {
      playingController.add(true);
    }
    if (hasRenderedFrame && !playbackRestartController.isClosed) {
      playbackRestartController.add(null);
    }
  }

  @override
  Future<void> open(
    Media media, {
    bool play = true,
    bool isLive = false,
    List<SubtitleTrack>? externalSubtitles,
    Duration? timelineDuration,
    Duration timelineOffset = Duration.zero,
  }) async {
    await onOpen(this, media);
  }

  @override
  Future<void> setVolume(double volume) async {
    _state = _state.copyWith(volume: volume);
  }

  @override
  Future<void> setProperty(String name, String value) async {
    properties[name] = value;
  }

  @override
  Future<bool> setVisible(bool visible, {bool restoreOnWindowVisible = false}) async {
    visibilityHistory.add(visible);
    return true;
  }

  @override
  Future<void> stop() async {
    _state = _state.copyWith(playing: false);
  }

  @override
  Future<void> abandonAudioFocus() async {}

  @override
  Future<void> dispose({bool preserveDisplayMode = false}) async {
    disposed = true;
    await playingController.close();
    await completedController.close();
    await bufferingController.close();
    await positionController.close();
    await durationController.close();
    await errorController.close();
    await playbackRestartController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('DlnaCastPlayerScreen fallback ladder and TV error dialog', () {
    testWidgets('retries via Happy-Eyeballs relay first, then switches backend before showing error UI', (
      tester,
    ) async {
      final service = DlnaReceiverService(
        isSupportedOverride: true,
        enableSsdp: false,
        preferredPort: 0,
        udnProvider: () async => 'test-udn-cast-screen',
        friendlyNameProvider: () async => 'DSplay Test TV',
        acquireMulticastLock: () async => true,
        releaseMulticastLock: () async {},
      );
      addTearDown(service.dispose);
      await tester.runAsync(() => service.start());

      const sourceUri = 'http://huosa.douyucdn2.cn/live/9999.flv?wsAuth=abc';
      const initialMedia = DlnaMediaMetadata(uri: sourceUri, title: '斗鱼直播间', isLiveHint: true);

      final attempts = <({bool useExoPlayer, String uri})>[];
      final players = <_FakePlayer>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: DlnaCastPlayerScreen(
            service: service,
            initialMedia: initialMedia,
            enableAndroidBackendFallbackOverride: true,
            playerFactory: ({required useExoPlayer, required hardwareDecoding}) {
              final player = _FakePlayer(
                useExoPlayer: useExoPlayer,
                onOpen: (p, media) async {
                  attempts.add((useExoPlayer: p.useExoPlayer, uri: media.uri));
                },
              );
              players.add(player);
              return player;
            },
          ),
        ),
      );

      // Let _initialize() create the first player (MPV) and attachDelegate sync initialMedia.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(attempts, hasLength(1));
      expect(attempts[0].useExoPlayer, isFalse);
      expect(attempts[0].uri, sourceUri);
      expect(players.first.properties['hwdec'], isNotNull);

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
      expect(scaffold.backgroundColor, Colors.transparent);

      // 1st failure before first frame -> should retry via local Happy-Eyeballs relay on same backend (MPV).
      players.last.emitError('Connection to tcp://[240e:...]:80 failed: Network is unreachable');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(attempts, hasLength(2));
      expect(attempts[1].useExoPlayer, isFalse);
      expect(attempts[1].uri, startsWith('http://127.0.0.1:${service.port}/dlna/relay?token='));
      expect(find.text('投屏播放失败'), findsNothing);

      // 2nd failure (still no frame) -> should switch backend (MPV -> ExoPlayer) keeping relay URI.
      players.last.emitError('Relay timed out on MPV');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(attempts, hasLength(3));
      expect(attempts[2].useExoPlayer, isTrue);
      expect(attempts[2].uri, startsWith('http://127.0.0.1:${service.port}/dlna/relay?token='));
      expect(find.text('投屏播放失败'), findsNothing);

      // 3rd failure -> fallback ladder exhausted -> show error UI.
      players.last.emitError('ExoPlayer failed too');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('投屏播放失败'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('退出'), findsOneWidget);
    });

    testWidgets('error card autofocuses 重试, switches focus with TV D-pad Left/Right, and executes 重试 and 退出', (
      tester,
    ) async {
      final service = DlnaReceiverService(
        isSupportedOverride: true,
        enableSsdp: false,
        preferredPort: 0,
        udnProvider: () async => 'test-udn-dpad',
        friendlyNameProvider: () async => 'DSplay Test TV',
        acquireMulticastLock: () async => true,
        releaseMulticastLock: () async {},
      );
      addTearDown(service.dispose);
      await tester.runAsync(() => service.start());

      const sourceUri = 'http://cdn.example.com/live/room.flv';
      const initialMedia = DlnaMediaMetadata(uri: sourceUri, title: 'D-Pad 测试', isLiveHint: true);
      final players = <_FakePlayer>[];
      var openCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => DlnaCastPlayerScreen(
                          service: service,
                          initialMedia: initialMedia,
                          enableAndroidBackendFallbackOverride: false,
                          playerFactory: ({required useExoPlayer, required hardwareDecoding}) {
                            final player = _FakePlayer(
                              useExoPlayer: useExoPlayer,
                              onOpen: (_, _) async {
                                openCount++;
                              },
                            );
                            players.add(player);
                            return player;
                          },
                        ),
                      ),
                    );
                  },
                  child: const Text('Launch'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(openCount, 1);

      // Fail direct attempt -> triggers relay attempt; fail relay -> shows error card.
      players.last.emitError('direct err');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      players.last.emitError('relay err');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('投屏播放失败'), findsOneWidget);
      expect(openCount, 2);

      // Verify 重试 button owns focus initially.
      final retryFocus = FocusManager.instance.primaryFocus;
      expect(retryFocus, isNotNull);
      expect(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is Focus && w.focusNode == retryFocus),
          matching: find.text('重试'),
        ),
        findsOneWidget,
      );

      // D-pad Right moves focus to 退出, D-pad Left moves focus back to 重试.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      final exitFocusedNode = FocusManager.instance.primaryFocus;
      expect(exitFocusedNode, isNot(equals(retryFocus)));
      expect(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is Focus && w.focusNode == exitFocusedNode),
          matching: find.text('退出'),
        ),
        findsOneWidget,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, equals(retryFocus));

      // Pressing Select on 重试 retries playback and clears the error card.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(openCount, 3);
      expect(find.text('投屏播放失败'), findsNothing);

      // Fail retry (fail direct/relay again) to bring error card back, then ArrowRight + Select on 退出 pops route.
      players.last.emitError('retry err 1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      players.last.emitError('retry err 2');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('投屏播放失败'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is Focus && w.focusNode == FocusManager.instance.primaryFocus),
          matching: find.text('退出'),
        ),
        findsOneWidget,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('投屏播放失败'), findsNothing);
      expect(find.text('Launch'), findsOneWidget);
    });

    testWidgets('punches transparent video hole through Scaffold once first frame renders', (tester) async {
      final service = DlnaReceiverService(
        isSupportedOverride: true,
        enableSsdp: false,
        preferredPort: 0,
        udnProvider: () async => 'test-udn-hole-punch',
        friendlyNameProvider: () async => 'DSplay Test TV',
        acquireMulticastLock: () async => true,
        releaseMulticastLock: () async {},
      );
      addTearDown(service.dispose);
      await tester.runAsync(() => service.start());

      const initialMedia = DlnaMediaMetadata(
        uri: 'http://cdn.example.com/live/room.flv',
        title: '透窗测试',
        isLiveHint: true,
      );
      final players = <_FakePlayer>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: DlnaCastPlayerScreen(
            service: service,
            initialMedia: initialMedia,
            playerFactory: ({required useExoPlayer, required hardwareDecoding}) {
              final player = _FakePlayer(useExoPlayer: useExoPlayer, onOpen: (_, _) async {});
              players.add(player);
              return player;
            },
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, Colors.transparent);

      // Before first frame: Video holds opaque black background.
      final videoBoxBefore = tester.widget<ColoredBox>(
        find.descendant(of: find.byType(Video), matching: find.byType(ColoredBox)).first,
      );
      expect(videoBoxBefore.color, Colors.black);

      // Once first frame renders: Video turns transparent so native SurfaceView shows through.
      players.single.emitPlaying(hasRenderedFrame: true);
      await tester.pump();
      final videoBoxAfter = tester.widget<ColoredBox>(
        find.descendant(of: find.byType(Video), matching: find.byType(ColoredBox)).first,
      );
      expect(videoBoxAfter.color, Colors.transparent);
    });
  });
}
