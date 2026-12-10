import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/library/scrapers/server_metadata_provider.dart';
import 'package:dsplay/session/app_session_models.dart';

void main() {
  const official = ServerMetadataProvider.defaultOfficialMetadataUrl;

  SelfHostedSession session(String serverUrl, {String token = 'acct-token'}) =>
      SelfHostedSession(serverUrl: serverUrl, username: 'user', accessToken: token);

  group('metadata endpoint resolution', () {
    test('an empty override keeps the official service', () {
      final result = ServerMetadataProvider.resolveEndpoint(session(official));
      expect(result.serverUrl, official);
      expect(result.accessToken, 'acct-token');
      expect(result.isOfficial, isTrue);

      final anonymous = ServerMetadataProvider.resolveEndpoint(null);
      expect(anonymous.serverUrl, official);
      expect(anonymous.accessToken, isNull);
      expect(anonymous.isOfficial, isTrue);
    });

    test('a self-hosted URL is used as-is and does not inherit an unrelated token', () {
      final result = ServerMetadataProvider.resolveEndpoint(
        session('https://library.example.test'),
        overrideUrl: 'https://metadata.example.test/',
      );
      expect(result.serverUrl, 'https://metadata.example.test');
      expect(result.accessToken, isNull);
      expect(result.isOfficial, isFalse);
    });

    test('an explicit token wins over the saved session token', () {
      final result = ServerMetadataProvider.resolveEndpoint(
        session('https://metadata.example.test', token: 'login-token'),
        overrideUrl: 'https://metadata.example.test',
        overrideToken: ' typed-token ',
      );
      expect(result.accessToken, 'typed-token');
    });

    test('the login token is reused only when the override points at the same server', () {
      final same = ServerMetadataProvider.resolveEndpoint(
        session('https://metadata.example.test/', token: 'login-token'),
        overrideUrl: 'https://metadata.example.test',
      );
      expect(same.accessToken, 'login-token');

      final other = ServerMetadataProvider.resolveEndpoint(
        session('https://account.example.test', token: 'login-token'),
        overrideUrl: 'https://metadata.example.test',
      );
      expect(other.accessToken, isNull);
    });

    test('an override equal to the official URL is treated as official', () {
      final result = ServerMetadataProvider.resolveEndpoint(
        session(official, token: 'official-token'),
        overrideUrl: '$official/',
      );
      expect(result.serverUrl, official);
      expect(result.accessToken, 'official-token');
      expect(result.isOfficial, isTrue);
    });

    test('an invalid override falls back to the official service', () {
      for (final invalid in ['', '   ', 'http://', 'not a url']) {
        final result = ServerMetadataProvider.resolveEndpoint(session(official), overrideUrl: invalid);
        expect(result.serverUrl, official, reason: invalid);
        expect(result.isOfficial, isTrue, reason: invalid);
      }
    });

    test('sameServer compares origin and path, ignoring trailing slashes', () {
      expect(ServerMetadataProvider.sameServer('https://a.example/x/', 'https://a.example/x'), isTrue);
      expect(ServerMetadataProvider.sameServer('https://a.example', 'https://a.example/'), isTrue);
      expect(ServerMetadataProvider.sameServer('https://a.example/x', 'https://a.example/y'), isFalse);
      expect(ServerMetadataProvider.sameServer('https://a.example', 'http://a.example'), isFalse);
      expect(ServerMetadataProvider.sameServer('https://a.example:8443', 'https://a.example'), isFalse);
      expect(ServerMetadataProvider.sameServer('not a url', 'https://a.example'), isFalse);
    });
  });
}
