import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library_cloud/cloud_api_client.dart';
import 'package:ttplay/session/account_qr_login.dart';
import 'package:ttplay/session/app_session_controller.dart';
import 'package:ttplay/session/app_session_models.dart';
import '../test_helpers/prefs.dart';

// Run against a fresh local media-library process with open registration.
void main() {
  final base = Platform.environment['TTPLAY_QR_TEST_SERVER'];
  test('phone authorizes independent desktop, TV and web sessions on a live server', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    resetSharedPreferencesForTest();
    expect(Uri.parse(base!).host, isIn(['127.0.0.1', 'localhost']));
    final guest = CloudApiClient(baseUrl: base, accessToken: '');
    addTearDown(guest.close);
    final username = 'qr${DateTime.now().microsecondsSinceEpoch}';
    final reg = await guest.postJson(
      '/api/v1/auth/register',
      body: {
        'username': username,
        'password': 'Qr-fixture-${Random.secure().nextInt(1 << 30)}',
        'device': {'class': 'phone', 'name': '测试手机', 'platform': 'android'},
      },
    );
    final account = SelfHostedSession(
      serverUrl: base,
      username: username,
      accountId: reg['account']['id'] as String,
      accessToken: reg['access_token'] as String,
      masterKeyB64: base64Encode(List.generate(32, (_) => Random.secure().nextInt(256))),
    );
    final phone = CloudApiClient(baseUrl: base, accessToken: account.accessToken);
    addTearDown(phone.close);
    for (final kind in ['desktop', 'tv']) {
      final qr = await AccountQrLogin.start(
        guest,
        deviceClass: kind,
        platform: kind == 'desktop' ? 'windows' : 'android',
        deviceName: '示例设备',
      );
      final target = await AccountQrLogin.inspect(phone, qr.code);
      expect(target.deviceClass, kind);
      expect(await qr.poll(), isNull);
      expect(qr.scanned, isTrue);
      await target.confirm(phone, account);
      final restored = (await qr.poll())!;
      expect(restored.accountId, account.accountId);
      expect(restored.masterKeyB64, account.masterKeyB64);
      expect(restored.deviceClass, kind);
      expect(restored.accessToken, isNot(account.accessToken));
      final client = CloudApiClient(baseUrl: base, accessToken: restored.accessToken);
      addTearDown(client.close);
      expect((await client.getJson('/api/v1/auth/me'))['principal']['account_id'], account.accountId);
      await expectLater(qr.poll(), throwsA(isA<CloudApiException>()));
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final controller = AppSessionController(db: db);
      final reopened = AppSessionController(db: db);
      try {
        expect(await controller.completeQrLogin(restored, isCurrent: () => true), isTrue);
        await reopened.initialize();
        expect(reopened.selfHostedSession?.masterKeyB64, account.masterKeyB64);
        expect(reopened.selfHostedSession?.deviceClass, kind);
        expect(reopened.isSelfHosted, isTrue);
      } finally {
        controller.dispose();
        reopened.dispose();
        await db.close();
      }
    }
    final challenge = List.generate(32, (_) => Random.secure().nextInt(256));
    final web = await guest.postJson(
      '/api/v1/auth/qr',
      body: {
        'device_class': 'web',
        'device_name': '浏览器',
        'platform': 'Windows',
        'ephemeral_pubkey': base64Encode(challenge),
      },
    );
    final target = await AccountQrLogin.inspect(
      phone,
      'ttplay://account-login/${web['qr_id']}#${base64UrlEncode(challenge)}',
    );
    expect(target.prompt, '登录网页用户中心？');
    await target.confirm(phone, account);
    final received = await guest.postJson(
      '/api/v1/auth/qr/${web['qr_id']}/poll',
      body: {'poll_secret': web['poll_secret']},
    );
    expect(received['encrypted_hk'], isNull);
    expect(received['access_token'], isNotEmpty);
    final cancelled = await AccountQrLogin.start(guest, deviceClass: 'desktop', deviceName: 'PC', platform: 'windows');
    final cancelTarget = await AccountQrLogin.inspect(phone, cancelled.code);
    await cancelTarget.decline(phone);
    await expectLater(cancelled.poll(), throwsFormatException);
    final closed = await AccountQrLogin.start(guest, deviceClass: 'tv', deviceName: 'TV', platform: 'android');
    await closed.cancel();
    await expectLater(AccountQrLogin.inspect(phone, closed.code), throwsFormatException);
  }, skip: base == null ? 'Set TTPLAY_QR_TEST_SERVER to an isolated local account server' : false);
}
