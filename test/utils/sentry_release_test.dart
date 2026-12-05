import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/main.dart' show formatSentryRelease;

void main() {
  test('formatSentryRelease formats version and short commit consistently with CI symbols', () {
    expect(formatSentryRelease(appVersion: '2.26.45', commit: '92b2f6a3c1234567890'), 'ttplay@2.26.45+92b2f6a');
    expect(formatSentryRelease(appVersion: '2.26.45+205', commit: '92b2f6a3c1234567890'), 'ttplay@2.26.45+92b2f6a');
    expect(formatSentryRelease(appVersion: '2.26.45', commit: ''), 'ttplay@2.26.45');
    expect(formatSentryRelease(appVersion: '', commit: '92b2f6a3c'), 'ttplay@92b2f6a');
    expect(formatSentryRelease(appVersion: '', commit: 'abc'), 'ttplay@abc');
    expect(formatSentryRelease(appVersion: '', commit: ''), 'ttplay@unknown');
  });
}
