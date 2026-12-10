import 'package:dsplay/widgets/path_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a path renders folders and file name inside a selection area', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PathText('/media/Movies/Arrival.2016.mkv'))),
    );

    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('/media/Movies/'), findsOneWidget);
    expect(find.text('Arrival.2016.mkv'), findsOneWidget);
    expect(find.byType(Tooltip), findsOneWidget);
  });

  testWidgets('a bare file name is rendered whole', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PathText('Arrival.2016.mkv'))));

    expect(find.text('Arrival.2016.mkv'), findsOneWidget);
    expect(find.byType(SelectionArea), findsOneWidget);
  });
}
