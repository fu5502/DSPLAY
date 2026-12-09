import 'package:dart_smb2/dart_smb2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/storage/smb_share_browser.dart';

void main() {
  group('SmbShareBrowser.mountableNames', () {
    Smb2ShareInfo share(String name, {int type = Smb2ShareType.diskTree, String remark = ''}) =>
        Smb2ShareInfo(name: name, type: type, remark: remark);

    test('keeps folder shares, drops IPC and device shares', () {
      final names = SmbShareBrowser.mountableNames([
        share('video'),
        share(r'IPC$', type: Smb2ShareType.ipc),
        share('printer', type: Smb2ShareType.printQueue),
        share('photo'),
      ]);
      expect(names, ['photo', 'video']);
    });

    test('sorts case-insensitively and puts hidden shares last', () {
      final names = SmbShareBrowser.mountableNames([
        share('Music'),
        share(r'C$'),
        share('docs'),
      ]);
      expect(names, ['docs', 'Music', r'C$']);
    });

    test('an empty reply lists nothing', () {
      expect(SmbShareBrowser.mountableNames(const []), isEmpty);
    });
  });
}
