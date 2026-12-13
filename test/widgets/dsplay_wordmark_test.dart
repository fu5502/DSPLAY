import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/widgets/dsplay_wordmark.dart';

void main() {
  Future<void> pumpWordmark(WidgetTester tester, {Widget wordmark = const DSplayWordmark()}) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: wordmark)),
      ),
    );
  }

  testWidgets('renders the DS and PLAY halves', (tester) async {
    await pumpWordmark(tester);

    expect(find.text('DS'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
  });

  testWidgets('exposes a single DSPLAY semantics label', (tester) async {
    final handle = tester.ensureSemantics();

    await pumpWordmark(tester);

    expect(find.bySemanticsLabel('DSPLAY'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('does not overflow in a 120px-wide box', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 120, child: DSplayWordmark())),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('renders on a dark theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Scaffold(body: Center(child: DSplayWordmark(fontSize: 22))),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('DS'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
  });

  testWidgets('renders on a light theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(body: Center(child: DSplayWordmark(fontSize: 22))),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('DS'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
  });

  testWidgets('scales down instead of overflowing at 2x text scale', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: const Scaffold(
            body: Center(child: SizedBox(width: 118, child: DSplayWordmark())),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
