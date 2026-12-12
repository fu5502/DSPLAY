import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../media/account_preferences.dart';
import '../utils/app_logger.dart';
import 'settings_service.dart';

/// Keeps account-preference writes that the media server refused to store.
///
/// Some MediaBrowser-compatible servers (NAS media centres, for example)
/// answer the configuration write with their web UI instead of storing it.
/// Treating that as "this account is read-only" left every row disabled even
/// though the same values drive playback of mounted files and cloud-drive
/// libraries. The patch is kept here instead: rows stay editable, the merged
/// values reach playback through the account's normal `activePreferences`
/// path, and the key travels with the account's synced settings.
class AccountPreferencesLocalStore {
  const AccountPreferencesLocalStore();

  /// [AccountRef.key] → the keys last written for it, in
  /// [AccountPreferencesPatch.toJson] form.
  Future<AccountPreferencesPatch> read(String refKey) async {
    final raw = SettingsService.instanceOrNull?.read(SettingsService.accountPreferenceOverrides);
    return AccountPreferencesPatch.fromJson(_decodeEntry(_decodeAll(raw), refKey));
  }

  Future<void> write(String refKey, AccountPreferencesPatch patch) async {
    final service = SettingsService.instanceOrNull;
    if (service == null) return;
    final all = _decodeAll(service.read(SettingsService.accountPreferenceOverrides));
    final existing = _decodeEntry(all, refKey);
    all[refKey] = {...existing, ...patch.toJson()};
    await service.write(SettingsService.accountPreferenceOverrides, jsonEncode(all));
  }

  /// Drop [keys] from [refKey]'s entry once the server stored them itself, so a
  /// stale local value cannot shadow what the server reports from now on.
  Future<void> remove(String refKey, Iterable<AccountPreferenceKey> keys) async {
    final service = SettingsService.instanceOrNull;
    if (service == null) return;
    final all = _decodeAll(service.read(SettingsService.accountPreferenceOverrides));
    final entry = _decodeEntry(all, refKey);
    if (entry.isEmpty) return;
    var changed = false;
    for (final key in keys) {
      if (entry.containsKey(key.name)) {
        entry.remove(key.name);
        changed = true;
      }
    }
    if (!changed) return;
    if (entry.isEmpty) {
      all.remove(refKey);
    } else {
      all[refKey] = entry;
    }
    await service.write(SettingsService.accountPreferenceOverrides, jsonEncode(all));
  }

  static Map<String, dynamic> _decodeAll(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (error, stackTrace) {
      appLogger.w('Account preference overrides are unreadable', error: error, stackTrace: stackTrace);
    }
    return {};
  }

  static Map<String, Object?> _decodeEntry(Map<String, dynamic> all, String refKey) {
    final entry = all[refKey];
    if (entry is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in entry.entries)
        if (key is String) key: value,
    };
  }
}

/// In-memory implementation for tests and for a settings service that has not
/// been initialised yet.
@visibleForTesting
class MemoryAccountPreferencesLocalStore extends AccountPreferencesLocalStore {
  MemoryAccountPreferencesLocalStore();

  final Map<String, Map<String, Object?>> _entries = {};

  @override
  Future<AccountPreferencesPatch> read(String refKey) async =>
      AccountPreferencesPatch.fromJson(Map.of(_entries[refKey] ?? const {}));

  @override
  Future<void> write(String refKey, AccountPreferencesPatch patch) async {
    _entries[refKey] = {...(_entries[refKey] ?? const {}), ...patch.toJson()};
  }

  @override
  Future<void> remove(String refKey, Iterable<AccountPreferenceKey> keys) async {
    final entry = _entries[refKey];
    if (entry == null) return;
    for (final key in keys) {
      entry.remove(key.name);
    }
    if (entry.isEmpty) _entries.remove(refKey);
  }
}
