import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:dsplay/i18n/strings.g.dart';
import 'package:dsplay/screens/settings/about_screen.dart';
import 'package:dsplay/screens/settings/licenses_screen.dart';
import 'package:dsplay/theme/mono_theme.dart';

void main() {
  setUpAll(() {
    PackageInfo.setMockInitialValues(
      appName: 'DSplay',
      packageName: 'com.ttainet.dsplay',
      version: '2.26.47',
      buildNumber: '207',
      buildSignature: '',
    );
  });

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  Widget buildTestApp(Widget child) {
    return TranslationProvider(
      child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: child),
    );
  }

  testWidgets('AboutScreen renders DSplay brand metadata, Plezy notice, and links', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp(const AboutScreen()));
    await tester.pumpAndSettle();

    expect(find.text('DS'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
    expect(find.text('Version 2.26.47'), findsOneWidget);
    expect(
      find.text(
        'Cross-platform smart media library and universal player for Plex, Jellyfin, Emby, cloud drives, NAS, and local media',
      ),
      findsOneWidget,
    );
    expect(find.text('Based on Plezy & TTPlay · GPL-3.0'), findsOneWidget);
    expect(find.text('Official Website'), findsOneWidget);
    expect(find.text('Play.Cfanok.com'), findsOneWidget);
    expect(find.text('Source Code'), findsOneWidget);
    expect(find.text('github.com/fu5502/DSPLAY'), findsOneWidget);
    expect(find.text('Based on Plezy'), findsOneWidget);
    expect(find.text('Open Source Licenses'), findsOneWidget);
    expect(find.text('© 2026 DSPlay'), findsOneWidget);
  });

  testWidgets('AboutScreen(embedded: true) renders Chinese copy cleanly without Scaffold wrapper', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.zh));
    addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

    await tester.pumpWidget(
      buildTestApp(const Scaffold(body: SingleChildScrollView(child: AboutScreen(embedded: true)))),
    );
    await tester.pumpAndSettle();

    expect(find.text('DS'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
    expect(find.text('版本 2.26.47'), findsOneWidget);
    expect(find.text('全平台智能媒体库与全能影音播放器，一站式聚合 Plex、Jellyfin、Emby、网盘、NAS 与本地影视资源'), findsOneWidget);
    expect(find.text('基于 Plezy 与 TTPlay 二次开发 · GPL-3.0'), findsOneWidget);
    expect(find.text('官方网站'), findsOneWidget);
    expect(find.text('开源仓库'), findsOneWidget);
    expect(find.text('上游项目致谢'), findsOneWidget);
    expect(find.text('开源许可证'), findsOneWidget);
    expect(find.text('© 2026 DSPlay'), findsOneWidget);
  });

  testWidgets('tapping Open Source Licenses navigates to LicensesScreen', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp(const AboutScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Source Licenses'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(LicensesScreen), findsOneWidget);
  });
}
