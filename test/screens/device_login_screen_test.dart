import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/screens/auth/device_login_screen.dart';
import 'package:dsplay/session/app_session_controller.dart';
import 'package:dsplay/utils/device_identity.dart';
import 'package:dsplay/utils/platform_detector.dart';

void main() {
  Future<void> openLogin(WidgetTester tester, {required bool tv}) async {
    TvDetectionService.debugSetAppleTVOverride(tv);
    DeviceIdentityService.debugOverride(const DeviceIdentity(platform: 'Windows', deviceName: 'TV test'));
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final controller = AppSessionController(db: db);
    addTearDown(() async {
      DeviceIdentityService.debugOverride(null);
      TvDetectionService.debugSetAppleTVOverride(null);
      controller.dispose();
      await db.close();
    });
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.windows),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(onPressed: () => openAccountLogin(context), child: const Text('登录并同步')),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(DeviceLoginScreen), findsNothing);
    await tester.tap(find.text('登录并同步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Desktop QR and password share a dismissible login dialog', (tester) async {
    await openLogin(tester, tv: false);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('扫码登录 DSplay'), findsOneWidget);
    await tester.tap(find.text('使用账号密码登录'));
    await tester.pump();
    expect(find.text('密码登录 DSplay'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceLoginScreen), findsNothing);
    expect(find.text('登录并同步'), findsOneWidget);
  });

  testWidgets('TV offers skip from the fullscreen QR page', (tester) async {
    await openLogin(tester, tv: true);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('登录这台电视'), findsOneWidget);
    await tester.tap(find.text('跳过登录，进入本机媒体库'));
    await tester.pumpAndSettle();
    expect(find.byType(DeviceLoginScreen), findsNothing);
    expect(find.text('登录并同步'), findsOneWidget);
  });
}
