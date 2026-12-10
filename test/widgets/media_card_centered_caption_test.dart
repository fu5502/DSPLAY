import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/media/media_backend.dart';
import 'package:dsplay/media/media_kind.dart';
import 'package:dsplay/services/settings_service.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/widgets/media_card.dart';

import '../test_helpers/prefs.dart';
import '../test_helpers/media_items.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Widget app(Widget child) => MaterialApp(
    theme: monoTheme(MonoPalette.dark),
    home: Scaffold(body: Center(child: child)),
  );

  final movie = testMediaItem(
    id: 'movie_1',
    backend: MediaBackend.plex,
    kind: MediaKind.movie,
    title: 'Test movie',
    year: 1999,
  );

  testWidgets('grid cards centre the title and the year caption', (tester) async {
    await tester.pumpWidget(
      app(
        SizedBox(
          width: 160,
          height: 264,
          child: MediaCard(item: movie, viewModeOverride: ViewMode.grid, isOffline: true),
        ),
      ),
    );

    final title = tester.widget<Text>(find.text('Test movie'));
    expect(title.textAlign, TextAlign.center);

    final year = tester.widget<Text>(find.text('1999'));
    expect(year.textAlign, TextAlign.center);

    // Both lines share the poster's centre line.
    final posterCenter = tester.getCenter(find.byType(ClipRRect).first).dx;
    expect(tester.getCenter(find.text('Test movie')).dx, moreOrLessEquals(posterCenter, epsilon: 1));
    expect(tester.getCenter(find.text('1999')).dx, moreOrLessEquals(posterCenter, epsilon: 1));
  });

  testWidgets('hub-row cards (fixed width and height) centre the same way', (tester) async {
    await tester.pumpWidget(
      app(MediaCard(item: movie, width: 200, height: 291, viewModeOverride: ViewMode.grid, isOffline: true)),
    );

    expect(tester.widget<Text>(find.text('Test movie')).textAlign, TextAlign.center);
    expect(tester.widget<Text>(find.text('1999')).textAlign, TextAlign.center);
  });

  testWidgets('centred episode captions keep one truncated line', (tester) async {
    final episode = testMediaItem(
      id: 'ep_1',
      backend: MediaBackend.plex,
      kind: MediaKind.episode,
      title: 'The Power',
      grandparentTitle: 'Regular Show',
      parentId: 'season_1',
      parentIndex: 1,
      index: 2,
    );

    await tester.pumpWidget(
      app(
        SizedBox(
          width: 160,
          height: 264,
          child: MediaCard(item: episode, viewModeOverride: ViewMode.grid, isOffline: true),
        ),
      ),
    );

    final captions = tester.widgetList<Text>(find.textContaining('The Power')).toList();
    expect(captions, isNotEmpty);
    expect(captions.every((text) => text.textAlign == TextAlign.center), isTrue);
    expect(captions.every((text) => text.maxLines == 1), isTrue);
  });
}
