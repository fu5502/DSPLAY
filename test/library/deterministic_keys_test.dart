import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/library/deterministic_keys.dart';
import 'package:dsplay/storage/storage_mount.dart';

void main() {
  test('Quark PC and all 6 OAuth drive providers produce colon-free IDs without root', () {
    const pcMount = StorageMount(
      id: '',
      kind: StorageKind.quark,
      displayName: '夸克 PC',
      config: {MountKeys.quarkMode: 'pc', 'linkedQuarkUid': '1528478023'},
    );
    expect(DeterministicKeys.canonicalSourceKey(pcMount), 'quark_pc_1528478023');
    expect(DeterministicKeys.deterministicSourceId(pcMount), 'quark_pc_1528478023');
    expect(DeterministicKeys.deterministicSourceId(pcMount), isNot(contains(':')));

    final expectedOAuth = <String, ({String subject, String expected})>{
      'quark-fn': (subject: 'cdce880e832c4d178c54bb59ad120f43', expected: 'quark_fn_cdce880e832c4d178c54bb59ad120f43'),
      '115': (subject: 'u115_99', expected: 'drive_115_u115_99'),
      '123': (subject: 'u123_88', expected: 'drive_123_u123_88'),
      'aliyun': (subject: 'uali_77', expected: 'drive_aliyun_uali_77'),
      'baidu': (subject: '12345678', expected: 'drive_baidu_12345678'),
      'onedrive-personal': (subject: 'ms_abc-123', expected: 'drive_onedrive_ms_abc-123'),
      '189': (subject: '13800000001', expected: 'drive_189_13800000001'),
      'guangyapan': (subject: 'gy-user-1', expected: 'drive_guangyapan_gy-user-1'),
      '139': (subject: '13900000001', expected: 'drive_139_13900000001'),
    };

    for (final entry in expectedOAuth.entries) {
      final mount = StorageMount(
        id: '',
        kind: StorageKind.oauthDrive,
        displayName: entry.key,
        config: {
          MountKeys.driveProvider: entry.key,
          MountKeys.driveAccount: entry.value.subject,
          MountKeys.driveRoot: 'ignored-subfolder-root',
          MountKeys.driveServer: 'https://a.example',
        },
      );
      expect(DeterministicKeys.canonicalSourceKey(mount), entry.value.expected);
      expect(DeterministicKeys.deterministicSourceId(mount), entry.value.expected);
      expect(DeterministicKeys.deterministicSourceId(mount), isNot(contains(':')));

      // Changing driveServer or driveRoot keeps the exact same unique ID.
      final movedMount = mount.copyWith(
        config: {...mount.config, MountKeys.driveServer: 'https://b.example', MountKeys.driveRoot: 'root'},
      );
      expect(DeterministicKeys.canonicalSourceKey(movedMount), entry.value.expected);
      expect(DeterministicKeys.deterministicSourceId(movedMount), entry.value.expected);
    }
  });

  test('normalizeCanonicalSourceKey keeps compatibility with legacy Quark and OAuth keys', () {
    expect(DeterministicKeys.normalizeCanonicalSourceKey('quark:1528478023'), 'quark_pc_1528478023');
    expect(DeterministicKeys.normalizeCanonicalSourceKey('quark:1528478023:0'), 'quark_pc_1528478023');
    expect(DeterministicKeys.normalizeCanonicalSourceKey('quark_1528478023'), 'quark_pc_1528478023');
    expect(DeterministicKeys.sameCanonicalSourceKey('quark:1528478023', 'quark_pc_1528478023'), isTrue);

    expect(DeterministicKeys.normalizeCanonicalSourceKey('drive:quark-fn:sub1:root'), 'quark_fn_sub1');
    expect(DeterministicKeys.normalizeCanonicalSourceKey('drive:115:u1:folder-9'), 'drive_115_u1');
    expect(DeterministicKeys.sameCanonicalSourceKey('drive:quark-fn:sub1:root', 'quark_fn_sub1'), isTrue);
    expect(DeterministicKeys.sameCanonicalSourceKey('quark_pc_1528478023', 'quark_fn_1528478023'), isFalse);
  });

  test('unsafe or overly long OAuth subjects fall back to bounded colon-free hash IDs', () {
    const weirdSubject = StorageMount(
      id: '',
      kind: StorageKind.oauthDrive,
      displayName: 'Weird',
      config: {MountKeys.driveProvider: '115', MountKeys.driveAccount: 'user:with/bad chars'},
    );
    final id = DeterministicKeys.deterministicSourceId(weirdSubject);
    expect(id, startsWith('drive_115_'));
    expect(id, isNot(contains(':')));
    expect(id, isNot(contains('/')));
    expect(id, isNot(contains(' ')));
    expect(id.length, 'drive_115_'.length + 24);
  });
}
