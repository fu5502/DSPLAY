import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ttplay/storage/drivers/oauth_drive_grant.dart';
import 'package:ttplay/storage/drivers/quark_fn_oauth.dart';
import 'package:ttplay/storage/storage_driver.dart';

void main() {
  test('tryParseQuarkFnCallbackUrl extracts nonce and error only for matching callback URL', () {
    expect(tryParseQuarkFnCallbackUrl('https://ttplay.local/oauth/quark-fn/callback?nonce=n-123'), (
      nonce: 'n-123',
      error: null,
    ));
    expect(tryParseQuarkFnCallbackUrl('https://ttplay.local/oauth/quark-fn/callback?error=access_denied'), (
      nonce: null,
      error: 'access_denied',
    ));
    expect(tryParseQuarkFnCallbackUrl('https://pan.quark.cn/open/v1/oauth/authorize?nonce=n-123'), isNull);
    expect(tryParseQuarkFnCallbackUrl('https://evil.ttplay.local/oauth/quark-fn/callback?nonce=n-123'), isNull);
    expect(tryParseQuarkFnCallbackUrl('http://ttplay.local/oauth/quark-fn/callback?nonce=n-123'), isNull);
  });

  test('fetchQuarkFnAuthUrl parses pan.quark.cn URL and rejects invalid gateway responses', () async {
    final okClient = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.toString(), 'https://oauth.fnnas.com/api/v1/oauth/getAuthUrl');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['authType'], 4);
      expect(body['grantType'], 'authorization_code');
      expect(body['redirectUrlToFrontend'], quarkFnCallbackUrl);
      expect(body['trimAppId'], OAuthDriveGrant.defaultFnApp);
      return http.Response(
        jsonEncode({
          'code': 0,
          'data': {'authUrlWithNonce': 'https://pan.quark.cn/open/v1/oauth/authorize?state=abc'},
        }),
        200,
      );
    });
    final uri = await fetchQuarkFnAuthUrl(httpClient: okClient);
    expect(uri.toString(), 'https://pan.quark.cn/open/v1/oauth/authorize?state=abc');

    final errCodeClient = MockClient((_) async => http.Response(jsonEncode({'code': 500, 'msg': 'gateway busy'}), 200));
    await expectLater(
      fetchQuarkFnAuthUrl(httpClient: errCodeClient),
      throwsA(isA<StorageException>().having((e) => e.message, 'message', 'gateway busy')),
    );

    final badHostClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'code': 0,
          'data': {'authUrlWithNonce': 'https://evil.example/oauth'},
        }),
        200,
      ),
    );
    await expectLater(
      fetchQuarkFnAuthUrl(httpClient: badHostClient),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.other)),
    );
  });

  test('exchangeQuarkFnNonceAndBuildGrant exchanges nonce, signs user/info, and builds OAuthDriveGrant', () async {
    final now = DateTime.utc(2026, 12, 4, 18, 0, 0);
    final nowUnix = now.millisecondsSinceEpoch ~/ 1000;
    final expectedTs = now.millisecondsSinceEpoch.toString();
    final expectedSig = sha256.convert(utf8.encode('GET&/open/v1/user/info&$expectedTs&fn-sign-1')).toString();

    final client = MockClient((req) async {
      if (req.url.toString() == 'https://oauth.fnnas.com/api/v1/oauth/exchangeToken') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['authType'], 4);
        expect(body['nonce'], 'nonce-1');
        expect(body['trimAppId'], OAuthDriveGrant.defaultFnApp);
        return http.Response(
          jsonEncode({
            'code': 0,
            'data': {
              'accessToken': 'fn-acc-1',
              'refreshToken': 'fn-ref-1',
              'expiresIn': 604800,
              'appId': 'fn-app-id-1',
              'signKey': 'fn-sign-1',
            },
          }),
          200,
        );
      }
      if (req.url.host == 'open-api-drive.quark.cn' && req.url.path == '/open/v1/user/info') {
        expect(req.headers['x-pan-client-id'], 'fn-app-id-1');
        expect(req.headers['x-pan-tm'], expectedTs);
        expect(req.headers['x-pan-token'], expectedSig);
        expect(req.url.queryParameters['access_token'], 'fn-acc-1');
        expect(req.url.queryParameters['req_id'], isNotEmpty);
        return http.Response(
          jsonEncode({
            'status': 0,
            'errno': 0,
            'data': {'user_id': 'qk-uid-1', 'nickname': '老傅'},
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      throw StateError('Unexpected request: ${req.method} ${req.url}');
    });

    final grant = await exchangeQuarkFnNonceAndBuildGrant(httpClient: client, nonce: 'nonce-1', now: now);
    expect(grant.provider, 'quark-fn');
    expect(grant.subject, 'qk-uid-1');
    expect(grant.label, '老傅');
    expect(grant.accessToken, 'fn-acc-1');
    expect(grant.refreshToken, 'fn-ref-1');
    expect(grant.expiresAt, nowUnix + 604800);
    expect(grant.issuedAt, nowUnix);
    expect(grant.fnClientId, 'fn-app-id-1');
    expect(grant.fnSignKey, 'fn-sign-1');
    expect(grant.fnApp, OAuthDriveGrant.defaultFnApp);
    expect(grant.tokenSource, '');

    final missingKeysClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'code': 0,
          'data': {'accessToken': 'fn-acc-only'},
        }),
        200,
      ),
    );
    await expectLater(
      exchangeQuarkFnNonceAndBuildGrant(httpClient: missingKeysClient, nonce: 'nonce-1', now: now),
      throwsA(isA<StorageException>().having((e) => e.kind, 'kind', StorageErrorKind.other)),
    );
  });
}
