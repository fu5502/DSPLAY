import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:dsplay/main.dart' show debugBeforeSend, formatSentryRelease, shouldRecordLogBreadcrumb;
import 'package:dsplay/utils/app_logger.dart';

void main() {
  setUp(() {
    setLoggerLevel(true);
    MemoryLogOutput.clearLogs();
  });

  tearDown(() {
    MemoryLogOutput.clearLogs();
  });

  test('formatSentryRelease formats version and short commit consistently with CI symbols', () {
    expect(formatSentryRelease(appVersion: '2.26.45', commit: '92b2f6a3c1234567890'), 'dsplay@2.26.45+92b2f6a');
    expect(formatSentryRelease(appVersion: '2.26.45+205', commit: '92b2f6a3c1234567890'), 'dsplay@2.26.45+92b2f6a');
    expect(formatSentryRelease(appVersion: '2.26.45', commit: ''), 'dsplay@2.26.45');
    expect(formatSentryRelease(appVersion: '', commit: '92b2f6a3c'), 'dsplay@92b2f6a');
    expect(formatSentryRelease(appVersion: '', commit: 'abc'), 'dsplay@abc');
    expect(formatSentryRelease(appVersion: '', commit: ''), 'dsplay@unknown');
  });

  test('shouldRecordLogBreadcrumb skips [CrashReporting] self-logs', () {
    expect(shouldRecordLogBreadcrumb('[CrashReporting] sending event=123 type=StateError'), isFalse);
    expect(shouldRecordLogBreadcrumb('Opening stream playback'), isTrue);
  });

  test('debugBeforeSend logs sending and dropped reasons to appLogger', () async {
    final sentEvent = SentryEvent(
      level: SentryLevel.error,
      exceptions: [SentryException(type: 'StateError', value: 'player state error')],
    );
    final kept = await debugBeforeSend(sentEvent, Hint());
    expect(kept, isNotNull);

    final droppedEvent = SentryEvent(
      level: SentryLevel.error,
      exceptions: [SentryException(type: 'DiscordStateException', value: 'discord closed')],
    );
    final dropped = await debugBeforeSend(droppedEvent, Hint());
    expect(dropped, isNull);

    final messages = MemoryLogOutput.getLogs().map((e) => e.message).toList();
    expect(messages.any((m) => m.contains('[CrashReporting] sending') && m.contains('type=StateError')), isTrue);
    expect(messages.any((m) => m.contains('[CrashReporting] dropped') && m.contains('reason=filtered')), isTrue);
  });
}
