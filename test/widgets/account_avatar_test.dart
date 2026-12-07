import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/session/app_session_models.dart';
import 'package:ttplay/widgets/account_avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<CircleAvatar> pumpAccountAvatar(WidgetTester tester, {SelfHostedSession? session}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: AccountAvatar(session: session))),
      ),
    );
    return tester.widget<CircleAvatar>(find.byType(CircleAvatar));
  }

  testWidgets('unauthenticated session shows geometric fox default avatar and loads bundled asset', (tester) async {
    final data = await rootBundle.load(AccountAvatar.defaultAvatarAsset);
    expect(data.lengthInBytes, greaterThan(0));

    final avatar = await pumpAccountAvatar(tester);

    expect(avatar.backgroundColor, AccountAvatar.defaultAvatarBackdrop);
    expect(avatar.backgroundImage, const AssetImage(AccountAvatar.defaultAvatarAsset));
    expect(avatar.foregroundImage, isNull);
    expect(avatar.child, isNull);
  });

  testWidgets('authenticated session without custom avatar uses geometric fox default avatar', (tester) async {
    final session = SelfHostedSession(
      serverUrl: 'https://play.example.com',
      username: 'lin',
      nickname: '小林',
      accessToken: 'token-1',
    );

    final avatar = await pumpAccountAvatar(tester, session: session);

    expect(avatar.backgroundImage, const AssetImage(AccountAvatar.defaultAvatarAsset));
    expect(avatar.foregroundImage, isNull);
    expect(avatar.child, isNull);
  });

  testWidgets('authenticated session with https avatar overlays network image over default fallback', (tester) async {
    final session = SelfHostedSession(
      serverUrl: 'https://play.example.com',
      username: 'lin',
      accessToken: 'token-1',
      avatar: '/avatars/lin.png',
    );

    final avatar = await pumpAccountAvatar(tester, session: session);

    expect(avatar.backgroundImage, const AssetImage(AccountAvatar.defaultAvatarAsset));
    expect(avatar.foregroundImage, isA<NetworkImage>());
    expect((avatar.foregroundImage! as NetworkImage).url, 'https://play.example.com/avatars/lin.png');
    expect(avatar.onForegroundImageError, isNotNull);
  });
}
