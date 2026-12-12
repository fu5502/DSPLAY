import 'package:dsplay/services/dsplay_server.dart';
import 'package:dsplay/session/app_session_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('migrateOfficialServerUrl', () {
    test('rewrites the retired official host', () {
      expect(migrateOfficialServerUrl('https://sync.cfanok.com'), dsplayOfficialBaseUrl);
      expect(migrateOfficialServerUrl('https://sync.cfanok.com/'), dsplayOfficialBaseUrl);
      expect(migrateOfficialServerUrl('https://SYNC.cfanok.com'), dsplayOfficialBaseUrl);
    });

    test('leaves self-hosted and empty values alone', () {
      expect(migrateOfficialServerUrl('https://media.example.com'), 'https://media.example.com');
      expect(migrateOfficialServerUrl(''), '');
      expect(migrateOfficialServerUrl('not a url'), 'not a url');
    });

    test('session normalization applies the migration', () {
      final session = SelfHostedSession(serverUrl: 'https://sync.cfanok.com/', username: 'user', accessToken: 'token');
      expect(session.serverUrl, dsplayOfficialBaseUrl);
    });
  });

  group('isOfficialServerUrl', () {
    test('matches both hosts that served the account service', () {
      expect(isOfficialServerUrl('https://play.cfanok.com'), isTrue);
      expect(isOfficialServerUrl('https://sync.cfanok.com'), isTrue);
      expect(isOfficialServerUrl('https://play.cfanok.com/path'), isTrue);
      expect(isOfficialServerUrl('https://PLAY.cfanok.com'), isTrue);
    });

    test('does not claim self-hosted or unrelated hosts', () {
      expect(isOfficialServerUrl('https://media.example.com'), isFalse);
      expect(isOfficialServerUrl('http://192.0.2.10:8090'), isFalse);
      expect(isOfficialServerUrl('play.cfanok.com'), isFalse);
      expect(isOfficialServerUrl(''), isFalse);
    });
  });
}
