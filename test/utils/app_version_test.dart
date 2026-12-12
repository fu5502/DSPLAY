import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:dsplay/utils/app_version.dart';

void main() {
  group('normalizeAppVersion', () {
    test('trims whitespace, leading v prefix, and build metadata', () {
      expect(normalizeAppVersion(' 2.26.48 '), '2.26.48');
      expect(normalizeAppVersion('v2.26.48'), '2.26.48');
      expect(normalizeAppVersion('V2.26.48+208'), '2.26.48');
      expect(normalizeAppVersion(''), '');
    });
  });

  group('resolveCurrentAppVersion', () {
    test('prefers non-empty compileTimeVersionOverride without invoking PackageInfo', () async {
      var loaderCalled = false;
      final resolved = await resolveCurrentAppVersion(
        compileTimeVersionOverride: 'v2.26.48+208',
        packageInfoLoader: () async {
          loaderCalled = true;
          return PackageInfo(appName: 'DSplay', packageName: 'io.github.fu5502.dsplay', version: '2.26.46', buildNumber: '206');
        },
      );

      expect(resolved, '2.26.48');
      expect(loaderCalled, isFalse);
    });

    test('falls back to PackageInfo when compileTimeVersionOverride is empty or whitespace', () async {
      var loaderCalled = false;
      final resolved = await resolveCurrentAppVersion(
        compileTimeVersionOverride: '   ',
        packageInfoLoader: () async {
          loaderCalled = true;
          return PackageInfo(
            appName: 'DSplay',
            packageName: 'io.github.fu5502.dsplay',
            version: '2.26.47+207',
            buildNumber: '207',
          );
        },
      );

      expect(resolved, '2.26.47');
      expect(loaderCalled, isTrue);
    });
  });

  group('isNewerVersion', () {
    test('compares semantic versions accurately', () {
      expect(isNewerVersion('2.26.48', '2.26.46'), isTrue);
      expect(isNewerVersion('2.26.48+208', '2.26.46'), isTrue);
      expect(isNewerVersion('2.26.46', '2.26.46'), isFalse);
      expect(isNewerVersion('2.26.46+207', '2.26.46'), isFalse);
      expect(isNewerVersion('2.26.45', '2.26.46'), isFalse);
    });
  });
}
