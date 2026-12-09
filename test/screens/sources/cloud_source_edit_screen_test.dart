import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/library_cloud/source_repository.dart';
import 'package:dsplay/screens/sources/cloud_source_edit_screen.dart';

const _source = CloudSource(id: 'library', kind: 'emby', name: 'Library', identityKey: 'library', status: 'active');

class _SourceRepository extends Fake implements CloudSourceRepository {
  final saving = Completer<int>();

  @override
  Future<DecryptedSourceCredential> fetchCredential(String sourceId) async => DecryptedSourceCredential(
    sourceId: sourceId,
    version: 1,
    keyEpoch: 1,
    status: 'active',
    payload: const {'base_url': 'https://example.test', 'username': 'viewer'},
  );

  @override
  Future<int> updateCredential({
    required String sourceId,
    required int baseVersion,
    required Map<String, dynamic> credentialPayload,
    String mode = 'refresh',
    String? normalizedIdentity,
  }) => saving.future;

  @override
  Future<CloudSource> getSource(String sourceId) async => _source;
}

void main() {
  testWidgets('saving an existing cloud source blocks Back and returns the result without closing a covering route', (
    tester,
  ) async {
    final repo = _SourceRepository();
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        home: const Scaffold(body: Text('sources')),
      ),
    );
    final editor = MaterialPageRoute<CloudSource>(
      builder: (_) => CloudSourceEditScreen(repo: repo, existingSource: _source),
    );
    final result = key.currentState!.push(editor);
    await tester.pumpAndSettle();
    await tester.tap(find.text('校验并保存'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    expect(editor.isCurrent, isTrue);

    final cover = MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('cover')));
    key.currentState!.push(cover);
    await tester.pump();
    repo.saving.complete(2);
    await tester.pumpAndSettle();
    expect(await result, same(_source));
    expect(cover.isCurrent, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('sources'), findsOneWidget);
  });
}
