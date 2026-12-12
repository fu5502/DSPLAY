import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/media/account_preferences.dart';
import 'package:dsplay/media/media_server_user_profile.dart';

/// The local fallback store serializes patches to settings JSON, so the
/// round-trip has to keep an explicit clear apart from a missing key and an
/// off switch apart from an unset one.
void main() {
  test('a patch round-trips enums, false, and an explicit clear', () {
    final patch = AccountPreferencesPatch({
      AccountPreferenceKey.preferredSubtitleLanguage: null,
      AccountPreferenceKey.autoSelectAudio: false,
      AccountPreferenceKey.subtitleMode: SubtitlePlaybackMode.onlyForced,
    });

    final restored = AccountPreferencesPatch.fromJson(jsonDecode(jsonEncode(patch.toJson())) as Map<String, Object?>);

    expect(restored.contains(AccountPreferenceKey.preferredSubtitleLanguage), isTrue);
    expect(restored[AccountPreferenceKey.preferredSubtitleLanguage], isNull);
    expect(restored.boolAt(AccountPreferenceKey.autoSelectAudio), isFalse);
    expect(restored[AccountPreferenceKey.subtitleMode], SubtitlePlaybackMode.onlyForced);
  });

  test('malformed entries are dropped instead of clearing a language', () {
    final restored = AccountPreferencesPatch.fromJson({
      'preferredAudioLanguage': 3,
      'autoSelectAudio': 'no',
      'subtitleMode': 'madeUpMode',
    });

    expect(restored.isEmpty, isTrue);
  });

  test('withPatch keeps the instance when there is nothing to apply', () {
    final prefs = AccountPreferences(preferredAudioLanguage: 'jpn');
    expect(identical(prefs.withPatch(AccountPreferencesPatch({})), prefs), isTrue);
  });
}
