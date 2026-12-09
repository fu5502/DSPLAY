import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/services/companion_remote/lan_identity_store.dart';
import 'package:dsplay/session/app_session_controller.dart';
import 'package:dsplay/session/app_session_models.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  const serverUrl = 'https://media.example.test';

  http.Response bootstrap(String registrationMode) => http.Response(
    jsonEncode({
      'code': 0,
      'protocol_version': 1,
      'min_protocol_version': 1,
      'registration_mode': registrationMode,
      'server_name': 'Test',
    }),
    200,
    headers: {'content-type': 'application/json'},
  );

  http.Response refusal(int status, String error, String message) => http.Response(
    jsonEncode({'code': status, 'error': error, 'message': message}),
    status,
    headers: {'content-type': 'application/json'},
  );

  AppSessionController controller(http.Client client) => AppSessionController(
    db: db,
    identityStore: LanIdentityStore(db),
    httpClient: client,
  );

  test('registration_closed is reported as closed registration, not bad credentials', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/v1/public/bootstrap')) return bootstrap('closed');
      if (request.url.path.endsWith('/api/v1/auth/register')) {
        return refusal(403, 'registration_closed', 'registration is closed');
      }
      fail('unexpected request ${request.url}');
    });

    await expectLater(
      controller(client).registerSelfHosted(
        serverUrl: serverUrl,
        username: 'newuser',
        password: 'password123',
      ),
      throwsA(
        isA<SelfHostedAuthException>().having(
          (e) => e.kind,
          'kind',
          SelfHostedAuthErrorKind.registrationClosed,
        ),
      ),
    );
  });

  test('an invalid invite code has its own error kind', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/v1/public/bootstrap')) return bootstrap('invite');
      if (request.url.path.endsWith('/api/v1/auth/register')) {
        return refusal(403, 'invalid_invite', 'invalid or expired invite code');
      }
      fail('unexpected request ${request.url}');
    });

    await expectLater(
      controller(client).registerSelfHosted(
        serverUrl: serverUrl,
        username: 'newuser',
        password: 'password123',
        inviteCode: 'WRONG',
      ),
      throwsA(
        isA<SelfHostedAuthException>().having(
          (e) => e.kind,
          'kind',
          SelfHostedAuthErrorKind.invalidInvite,
        ),
      ),
    );
  });

  test('a duplicate username is reported as an existing account', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/v1/public/bootstrap')) return bootstrap('invite');
      if (request.url.path.endsWith('/api/v1/auth/register')) {
        return refusal(409, 'conflict', 'username or email already exists');
      }
      fail('unexpected request ${request.url}');
    });

    await expectLater(
      controller(client).registerSelfHosted(
        serverUrl: serverUrl,
        username: 'taken',
        password: 'password123',
        inviteCode: 'ABCD2345EFGH',
      ),
      throwsA(
        isA<SelfHostedAuthException>().having(
          (e) => e.kind,
          'kind',
          SelfHostedAuthErrorKind.accountExists,
        ),
      ),
    );
  });
}
