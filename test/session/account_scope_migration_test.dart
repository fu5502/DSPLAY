import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dsplay/session/app_session_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SelfHostedSession session(String serverUrl) =>
      SelfHostedSession(serverUrl: serverUrl, username: 'alice', accessToken: 'token', accountId: 'acc-1');

  test('official URL moves keep one account namespace', () {
    final play = session('https://play.cfanok.com');
    final sync = session('https://sync.cfanok.com');
    final expected = sha256.convert(utf8.encode(jsonEncode(['https://sync.cfanok.com', 'acc-1']))).toString();

    // Records were keyed and sealed under the original official host; the
    // current URL must not change the namespace or every record is orphaned.
    expect(play.scopeKey, expected);
    expect(sync.scopeKey, expected);
  });

  test('the post-move host does not silently become a second namespace', () {
    final moved = sha256.convert(utf8.encode(jsonEncode(['https://play.cfanok.com', 'acc-1']))).toString();
    expect(session('https://play.cfanok.com').scopeKey, isNot(moved));
  });

  test('self-hosted servers keep their own namespace', () {
    final custom = session('https://media.example.com');
    expect(custom.scopeKey, isNot(session('https://play.cfanok.com').scopeKey));
    expect(custom.scopeKey, sha256.convert(utf8.encode(jsonEncode(['https://media.example.com', 'acc-1']))).toString());
  });
}
