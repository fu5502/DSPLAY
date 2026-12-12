import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/focus/transport_keys.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/providers/playback_state_provider.dart';
import 'package:dsplay/services/settings_service.dart';
import 'package:dsplay/services/video_volume_controller.dart';
import 'package:dsplay/utils/platform_detector.dart';
import 'package:dsplay/widgets/overlay_sheet.dart';
import 'package:dsplay/widgets/video_controls/player_chrome_controller.dart';
import 'package:dsplay/widgets/video_controls/video_controls.dart';
import 'package:dsplay/widgets/video_controls/widgets/player_toast_indicator.dart';

import '../test_helpers/media_items.dart';
import '../test_helpers/prefs.dart';
import '../test_helpers/theme.dart';
import '../test_helpers/watch_together_fakes.dart';

/// The mobile toolbar's fullscreen button is the phone's landscape lock: one
/// tap goes landscape + immersive, the next comes back to portrait. Exiting
/// pins portrait, or a phone still held sideways would stay landscape.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSyncPlayer player;
  late PlayerChromeController chrome;
  late PlayerToastController toast;
  late VideoVolumeController volume;
  late PlaybackStateProvider playbackState;
  late AppDatabase database;

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await initializeDateFormatting('en');
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    final settings = await SettingsService.getInstance();

    TvDetectionService.debugSetAppleTVOverride(false);
    PlatformDetector.debugSetIsDesktopOSOverride(false);

    database = AppDatabase.forTesting(NativeDatabase.memory());
    player = FakeSyncPlayer();
    chrome = PlayerChromeController();
    toast = PlayerToastController();
    volume = VideoVolumeController(player: player, settings: settings, initialVolume: 100);
    playbackState = PlaybackStateProvider();
  });

  tearDown(() async {
    TvDetectionService.debugSetAppleTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    volume.dispose();
    playbackState.dispose();
    chrome.dispose();
    toast.dispose();
    await database.close();
  });

  testWidgets('fullscreen goes landscape then back to portrait', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    // Rotation lock defaults on for the player; start this test unlocked so
    // the first tap is the one that enters fullscreen.
    await SettingsService.instance.write(SettingsService.rotationLocked, false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: database),
          ChangeNotifierProvider<PlaybackStateProvider>.value(value: playbackState),
        ],
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android, extensions: const [testMonoTokens]),
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: OverlaySheetHost(
                child: PlexVideoControls(
                  player: player,
                  volumeController: volume,
                  metadata: testMediaItem(id: 'mobile-fullscreen'),
                  toastController: toast,
                  chromeController: chrome,
                  canNavigateMediaItems: false,
                  onPlayPauseRequested: (command) async {
                    await switch (command) {
                      TransportCommand.play => player.play(),
                      TransportCommand.pause => player.pause(),
                      TransportCommand.toggle => player.playOrPause(),
                    };
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    chrome.show();
    await tester.pump(const Duration(milliseconds: 300));

    // The player wires rotation lock on open; start the assertions from here.
    calls.clear();

    await tester.tap(find.byTooltip(t.videoControls.fullscreenButton));
    await tester.pumpAndSettle();

    expect(SettingsService.instance.read(SettingsService.rotationLocked), isTrue);
    expect(calls.where((call) => call.method == 'SystemChrome.setEnabledSystemUIMode').map((call) => call.arguments), [
      'SystemUiMode.immersiveSticky',
    ]);
    expect(_orientationCalls(calls).last, ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight']);

    calls.clear();

    await tester.tap(find.byTooltip(t.videoControls.exitFullscreenButton));
    await tester.pumpAndSettle();

    expect(SettingsService.instance.read(SettingsService.rotationLocked), isFalse);
    expect(_orientationCalls(calls), [
      // Unlocking rotation first…
      [
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.portraitDown',
        'DeviceOrientation.landscapeRight',
      ],
      // …then portrait, pinned so a phone still held sideways does not bounce
      // straight back to landscape.
      ['DeviceOrientation.portraitUp'],
    ]);

    chrome.hide();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

List<dynamic> _orientationCalls(List<MethodCall> calls) => calls
    .where((call) => call.method == 'SystemChrome.setPreferredOrientations')
    .map((call) => call.arguments)
    .toList();
