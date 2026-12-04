import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/screens/storage/storage_visuals.dart';
import 'package:ttplay/storage/oauth_drive_provider.dart';
import 'package:ttplay/storage/storage_mount.dart';
import 'package:ttplay/widgets/app_icon.dart';

void main() {
  group('storageVisualSpec & StorageKindBadge', () {
    const legacyMonograms = ['夸', '115', '123', '阿', '百'];

    test('all cloud drive providers and quark kind declare existing PNG asset icons', () {
      for (final provider in OAuthDriveProvider.values) {
        final spec = storageVisualSpec(StorageKind.oauthDrive, provider: provider);
        expect(spec.assetPath, isNotNull, reason: 'Missing assetPath for ${provider.id}');
        expect(spec.assetPath, startsWith('assets/drive_icons/'));
        expect(spec.assetPath, endsWith('.png'));
        expect(
          File(spec.assetPath!).existsSync(),
          isTrue,
          reason: 'Asset file does not exist on disk: ${spec.assetPath}',
        );
      }

      final quarkSpec = storageVisualSpec(StorageKind.quark);
      expect(quarkSpec.assetPath, 'assets/drive_icons/quark.png');
      expect(File(quarkSpec.assetPath!).existsSync(), isTrue);
    });

    for (final brightness in [Brightness.dark, Brightness.light]) {
      testWidgets('renders official asset images for all 6 cloud drives ($brightness)', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: Column(
                children: [
                  for (final provider in OAuthDriveProvider.values)
                    StorageKindBadge(kind: StorageKind.oauthDrive, provider: provider),
                  const StorageKindBadge(kind: StorageKind.quark),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        for (final text in legacyMonograms) {
          expect(find.text(text), findsNothing, reason: 'Legacy monogram "$text" should not render');
        }

        final images = tester.widgetList<Image>(find.byType(Image)).toList();
        expect(images, hasLength(OAuthDriveProvider.values.length + 1));

        for (var i = 0; i < OAuthDriveProvider.values.length; i++) {
          final expectedAsset = storageVisualSpec(
            StorageKind.oauthDrive,
            provider: OAuthDriveProvider.values[i],
          ).assetPath!;
          expect(images[i].image, equals(AssetImage(expectedAsset)));
        }
        expect(images.last.image, equals(const AssetImage('assets/drive_icons/quark.png')));
      });
    }

    testWidgets('non-brand storage kinds still render AppIcon without asset Image', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                StorageKindBadge(kind: StorageKind.local),
                StorageKindBadge(kind: StorageKind.smb),
                StorageKindBadge(kind: StorageKind.webdav),
                StorageKindBadge(kind: StorageKind.oauthDrive),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(AppIcon), findsNWidgets(4));
    });
  });
}
