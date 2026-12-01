import 'dart:async';

import 'app_logger.dart';

/// Keep one toolbar click identifiable through the background scan and its
/// throttled HTTP calls, including when a second click is skipped on cooldown.
abstract final class QuarkScanLog {
  static final _refreshKey = Object();
  static int _nextRefresh = 0;

  static Future<T> manual<T>(Future<T> Function() action) =>
      runZoned(action, zoneValues: {_refreshKey: ++_nextRefresh});

  static bool get isManual => Zone.current[_refreshKey] != null;
  static String get _tag => isManual ? '[夸克扫描 #${Zone.current[_refreshKey]}]' : '[夸克扫描]';
  static String source(String id) => '源#${id.hashCode.toRadixString(16)}';

  static void event(String message) {
    if (isManual) {
      appLogger.i('$_tag $message');
    } else {
      appLogger.d('$_tag $message');
    }
  }

  static void detail(String message) => appLogger.d('$_tag $message');
  static void warning(String message) => appLogger.w('$_tag $message');
}
