import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/utils/platform_detector.dart';

void main() {
  setUp(() {
    TvDetectionService.debugReset();
    addTearDown(TvDetectionService.debugReset);
  });

  test('concurrent callers wait for TV detection', () async {
    final detection = Completer<void>();
    TvDetectionService.debugDetectionGate = detection.future;

    final first = TvDetectionService.getInstance(forceTv: true);
    var secondCompleted = false;
    final second = TvDetectionService.getInstance();
    unawaited(second.then((_) => secondCompleted = true));
    await Future<void>.delayed(Duration.zero);

    expect(secondCompleted, isFalse);
    detection.complete();

    final instances = await Future.wait([first, second]);
    expect(identical(instances.first, instances.last), isTrue);
    expect(instances.first.isTV, isTrue);
  });

  group('detectAndroidTvFromSystemFeatures', () {
    test('detects leanback devices', () {
      final detection = detectAndroidTvFromSystemFeatures([
        'android.software.leanback',
        'android.hardware.touchscreen',
      ]);

      expect(detection.isTv, isTrue);
      expect(detection.reasons, contains('leanback'));
      expect(detection.reasons, isNot(contains('no_touchscreen')));
    });

    test('detects Fire TV even when touchscreen is present', () {
      final detection = detectAndroidTvFromSystemFeatures(['amazon.hardware.fire_tv', 'android.hardware.touchscreen']);

      expect(detection.isTv, isTrue);
      expect(detection.reasons, contains('fire_tv'));
      expect(detection.reasons, isNot(contains('no_touchscreen')));
    });

    test('detects devices without real touchscreen capability', () {
      final detection = detectAndroidTvFromSystemFeatures(['android.hardware.faketouch']);

      expect(detection.isTv, isTrue);
      expect(detection.reasons, contains('no_touchscreen'));
    });

    test('detects television feature', () {
      final detection = detectAndroidTvFromSystemFeatures([
        'android.hardware.type.television',
        'android.hardware.touchscreen',
      ]);

      expect(detection.isTv, isTrue);
      expect(detection.reasons, contains('television_feature'));
    });

    test('does not classify touchscreen-only devices as TV', () {
      final detection = detectAndroidTvFromSystemFeatures(['android.hardware.touchscreen']);

      expect(detection.isTv, isFalse);
      expect(detection.reasons, isEmpty);
    });

    test('does not classify empty feature lists as no-touchscreen TVs', () {
      final detection = detectAndroidTvFromSystemFeatures(const []);

      expect(detection.isTv, isFalse);
      expect(detection.reasons, isEmpty);
    });

    test('classifies automotive head units as cars, not TVs', () {
      final detection = detectAndroidTvFromSystemFeatures([
        'android.hardware.type.automotive',
        'android.hardware.touchscreen',
      ]);

      expect(detection.isAutomotive, isTrue);
      expect(detection.isTv, isFalse);
    });

    test('rotary-only head units are cars despite reporting no touchscreen', () {
      final detection = detectAndroidTvFromSystemFeatures(['android.hardware.type.automotive']);

      expect(detection.isAutomotive, isTrue);
      expect(detection.isTv, isFalse);
      expect(detection.reasons, contains('no_touchscreen'));
    });

    test('automotive vetoes a stray leanback flag from an OEM image', () {
      final detection = detectAndroidTvFromSystemFeatures([
        'android.hardware.type.automotive',
        'android.software.leanback',
        'android.hardware.touchscreen',
      ]);

      expect(detection.isAutomotive, isTrue);
      expect(detection.isTv, isFalse);
    });

    test('ordinary devices are not automotive', () {
      final detection = detectAndroidTvFromSystemFeatures(['android.hardware.touchscreen']);

      expect(detection.isAutomotive, isFalse);
    });
  });

  group('pictureInPictureAllowed', () {
    bool allowed({bool host = true, bool appleTv = false, bool tv = false, bool automotive = false}) =>
        pictureInPictureAllowed(
          hostSupportsPictureInPicture: host,
          isAppleTv: appleTv,
          isTv: tv,
          isAutomotive: automotive,
        );

    test('a plain handheld host may float a player', () {
      expect(allowed(), isTrue);
    });

    test('automotive vetoes a host that otherwise supports PiP', () {
      expect(allowed(automotive: true), isFalse);
    });

    test('TV form factors veto a host that otherwise supports PiP', () {
      expect(allowed(tv: true), isFalse);
      expect(allowed(appleTv: true), isFalse);
    });

    test('a host without PiP is never allowed, whatever the form factor', () {
      expect(allowed(host: false), isFalse);
      expect(allowed(host: false, automotive: true), isFalse);
    });
  });

  group('isPackagedExecutablePath', () {
    test('a WindowsApps executable path is a packaged install', () {
      expect(
        PlatformDetector.isPackagedExecutablePath(
          r'C:\Program Files\WindowsApps\edde746.Plezy_2.11.0.0_x64__13q3sv6jzathm\plezy.exe',
        ),
        isTrue,
      );
    });

    test('the package directory is matched however it is cased', () {
      expect(
        PlatformDetector.isPackagedExecutablePath(
          r'c:\program files\windowsapps\edde746.Plezy_2.11.0.0_x64__13q3sv6jzathm\plezy.exe',
        ),
        isTrue,
        reason:
            'Windows paths are case-insensitive; a casing difference must not restore '
            'the updater and donation link inside a read-only package',
      );
    });

    test('installed and portable executable paths are not packaged installs', () {
      expect(PlatformDetector.isPackagedExecutablePath(r'C:\Program Files\Plezy\plezy.exe'), isFalse);
      expect(PlatformDetector.isPackagedExecutablePath(r'D:\portable\plezy-windows-x64\plezy.exe'), isFalse);
    });

    test('a directory whose name merely starts the same is not a package', () {
      expect(
        PlatformDetector.isPackagedExecutablePath(r'C:\Users\someone\Downloads\WindowsApps-backup\plezy.exe'),
        isFalse,
      );
    });
  });

  group('isTablet', () {
    Future<bool> isTabletAt(WidgetTester tester, Size size, double devicePixelRatio) async {
      late bool result;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size, devicePixelRatio: devicePixelRatio),
          child: Builder(
            builder: (ctx) {
              result = PlatformDetector.isTablet(ctx);
              return const SizedBox();
            },
          ),
        ),
      );
      return result;
    }

    testWidgets('classifies by the logical diagonal, independent of devicePixelRatio', (tester) async {
      // Logical pixels are already density-independent; a dpr-scaled
      // conversion inflated a low-density handset past the tablet threshold.
      expect(await isTabletAt(tester, const Size(390, 844), 3), isFalse, reason: 'high-density phone');
      expect(await isTabletAt(tester, const Size(360, 640), 1.5), isFalse, reason: 'low-density phone');
      expect(await isTabletAt(tester, const Size(820, 1180), 2), isTrue, reason: 'large tablet');
      expect(await isTabletAt(tester, const Size(600, 960), 2), isTrue, reason: 'small tablet at the 7-inch edge');
    });
  });

  group('TV capability gates', () {
    test('supportsDownloads and supportsRemoteControllerUI are enabled off TV', () async {
      await TvDetectionService.getInstance(forceTv: false);
      expect(PlatformDetector.isTV(), isFalse);
      expect(PlatformDetector.isAppleTV(), isFalse);
      expect(PlatformDetector.supportsDownloads(), isTrue);
      expect(PlatformDetector.supportsRemoteControllerUI(), isTrue);
    });

    test('supportsDownloads and supportsRemoteControllerUI are disabled on forced-TV', () async {
      await TvDetectionService.getInstance(forceTv: true);
      expect(PlatformDetector.isTV(), isTrue);
      expect(PlatformDetector.isAppleTV(), isFalse);
      expect(PlatformDetector.supportsDownloads(), isFalse);
      expect(PlatformDetector.supportsRemoteControllerUI(), isFalse);
    });

    test('supportsDownloads and supportsRemoteControllerUI are disabled on Apple TV', () {
      TvDetectionService.debugSetAppleTVOverride(true);
      expect(PlatformDetector.isTV(), isTrue);
      expect(PlatformDetector.isAppleTV(), isTrue);
      expect(PlatformDetector.supportsDownloads(), isFalse);
      expect(PlatformDetector.supportsRemoteControllerUI(), isFalse);
    });
  });

  group('isPadWideLayout and wide-screen routing', () {
    Future<({bool isPadWide, bool sideNav, bool desktopNonTv, bool isPhone, bool isMobile})> probeLayout(
      WidgetTester tester, {
      required TargetPlatform platform,
      required Size size,
    }) async {
      late ({bool isPadWide, bool sideNav, bool desktopNonTv, bool isPhone, bool isMobile}) result;
      await tester.pumpWidget(
        Theme(
          data: ThemeData(platform: platform),
          child: MediaQuery(
            data: MediaQueryData(size: size),
            child: Builder(
              builder: (ctx) {
                result = (
                  isPadWide: PlatformDetector.isPadWideLayout(ctx),
                  sideNav: PlatformDetector.shouldUseSideNavigation(ctx),
                  desktopNonTv: PlatformDetector.isDesktopNonTv(ctx),
                  isPhone: PlatformDetector.isPhone(ctx),
                  isMobile: PlatformDetector.isMobile(ctx),
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return result;
    }

    tearDown(() {
      PlatformDetector.debugSetIsDesktopOSOverride(null);
      TvDetectionService.debugReset();
    });

    testWidgets('enables Touch-Desktop V3 shell on MuMu and iPad landscape presets', (tester) async {
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      await TvDetectionService.getInstance(forceTv: false);

      // MuMu 1600x900 @ 240dpi -> 1067x600dp
      final mumu900 = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(1067, 600));
      expect(mumu900.isPadWide, isTrue);
      expect(mumu900.sideNav, isTrue);
      expect(mumu900.desktopNonTv, isTrue);
      expect(mumu900.isPhone, isFalse);
      expect(mumu900.isMobile, isTrue);

      // MuMu 1920x1080 @ 240dpi -> 1280x720dp
      final mumu1080 = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(1280, 720));
      expect(mumu1080.isPadWide, isTrue);
      expect(mumu1080.sideNav, isTrue);
      expect(mumu1080.desktopNonTv, isTrue);
      expect(mumu1080.isPhone, isFalse);

      // MuMu 1920x1080 @ 320dpi -> 960x540dp
      final mumu540 = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(960, 540));
      expect(mumu540.isPadWide, isTrue);
      expect(mumu540.sideNav, isTrue);
      expect(mumu540.desktopNonTv, isTrue);
      expect(mumu540.isPhone, isFalse);

      // iPad landscape 1180x820dp
      final ipadLandscape = await probeLayout(tester, platform: TargetPlatform.iOS, size: const Size(1180, 820));
      expect(ipadLandscape.isPadWide, isTrue);
      expect(ipadLandscape.sideNav, isTrue);
      expect(ipadLandscape.desktopNonTv, isTrue);
      expect(ipadLandscape.isPhone, isFalse);
    });

    testWidgets('keeps portrait Pad, landscape phones, default viewport, and Automotive out of Pad wide shell', (
      tester,
    ) async {
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      await TvDetectionService.getInstance(forceTv: false);

      // iPad portrait falls back to portrait bottom-bar shell
      final ipadPortrait = await probeLayout(tester, platform: TargetPlatform.iOS, size: const Size(820, 1180));
      expect(ipadPortrait.isPadWide, isFalse);
      expect(ipadPortrait.sideNav, isFalse);
      expect(ipadPortrait.desktopNonTv, isFalse);

      // Landscape phones keep mobile shell
      final phone852 = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(852, 393));
      expect(phone852.isPadWide, isFalse);
      expect(phone852.sideNav, isFalse);
      expect(phone852.isPhone, isTrue);

      final phone932 = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(932, 430));
      expect(phone932.isPadWide, isFalse);
      expect(phone932.sideNav, isFalse);
      expect(phone932.isPhone, isTrue);

      // Default 800x600 flutter_test viewport stays non-Pad
      final testDefault = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(800, 600));
      expect(testDefault.isPadWide, isFalse);
      expect(testDefault.sideNav, isFalse);

      // Android Automotive head unit never takes Pad wide shell
      TvDetectionService.debugSetAutomotiveOverride(true);
      final car = await probeLayout(tester, platform: TargetPlatform.android, size: const Size(1280, 720));
      expect(car.isPadWide, isFalse);
      expect(car.sideNav, isFalse);
    });
  });
}
