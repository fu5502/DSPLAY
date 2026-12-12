import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/navigation/navigation_tabs.dart';
import 'package:dsplay/theme/mono_theme.dart';
import 'package:dsplay/widgets/liquid_glass_tab_bar.dart';

Widget _wrapDock({
  required MonoPalette palette,
  required int selectedIndex,
  required ValueChanged<int> onDestinationSelected,
  NavigationTabId? longPressTabId,
  VoidCallback? onLongPressTab,
  bool showLabels = true,
}) {
  return MaterialApp(
    theme: monoTheme(palette),
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: LiquidGlassTabBar(
            tabs: phoneNavigationTabs,
            selectedIndex: selectedIndex,
            onDestinationSelected: onDestinationSelected,
            longPressTabId: longPressTabId,
            onLongPressTab: onLongPressTab,
            showLabels: showLabels,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders all 4 phoneNavigationTabs cleanly in light and oled palettes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final palette in [MonoPalette.light, MonoPalette.oled]) {
      await tester.pumpWidget(
        _wrapDock(
          palette: palette,
          selectedIndex: 0,
          onDestinationSelected: (_) {},
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('liquid_glass_tab_bar')), findsOneWidget);
      expect(find.byKey(const Key('liquid_glass_tab_indicator')), findsOneWidget);
      for (final tab in phoneNavigationTabs) {
        expect(find.text(tab.getLabel()), findsOneWidget);
      }
      expect(tester.getSize(find.byKey(const Key('liquid_glass_tab_bar'))).height, 58.0);
    }
  });

  testWidgets('tapping a tab invokes onDestinationSelected with its tab', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    int? selected;
    await tester.pumpWidget(
      _wrapDock(
        palette: MonoPalette.light,
        selectedIndex: 0,
        onDestinationSelected: (index) => selected = index,
      ),
    );
    await tester.pumpAndSettle();

    final serversIndex = phoneNavigationTabs.indexWhere((tab) => tab.id == NavigationTabId.servers);
    expect(serversIndex, greaterThanOrEqualTo(0));

    await tester.tap(find.text(phoneNavigationTabs[serversIndex].getLabel()));
    await tester.pumpAndSettle();

    expect(selected, serversIndex);
    expect(phoneNavigationTabs[selected!].id, NavigationTabId.servers);
  });

  testWidgets('horizontal drag across dock scrubs and selects target tab on release', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    int currentIndex = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return _wrapDock(
            palette: MonoPalette.light,
            selectedIndex: currentIndex,
            onDestinationSelected: (index) => setState(() => currentIndex = index),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    final barRect = tester.getRect(find.byKey(const Key('liquid_glass_tab_bar')));
    final start = Offset(barRect.left + 20, barRect.center.dy);
    final gesture = await tester.startGesture(start);
    await tester.pump();
    await gesture.moveTo(Offset(barRect.right - 20, barRect.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(currentIndex, phoneNavigationTabs.length - 1);
  });

  testWidgets('long-pressing discover tab invokes onLongPressTab', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var longPressed = false;
    await tester.pumpWidget(
      _wrapDock(
        palette: MonoPalette.light,
        selectedIndex: 0,
        onDestinationSelected: (_) {},
        longPressTabId: NavigationTabId.discover,
        onLongPressTab: () => longPressed = true,
      ),
    );
    await tester.pumpAndSettle();

    final discoverTab = phoneNavigationTabs.firstWhere((tab) => tab.id == NavigationTabId.discover);
    await tester.longPress(find.text(discoverTab.getLabel()));
    await tester.pumpAndSettle();

    expect(longPressed, isTrue);
  });

  testWidgets('showLabels false hides labels and sizes capsule height to 48.0', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapDock(
        palette: MonoPalette.light,
        selectedIndex: 0,
        onDestinationSelected: (_) {},
        showLabels: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final tab in phoneNavigationTabs) {
      expect(find.text(tab.getLabel()), findsNothing);
    }
    expect(tester.getSize(find.byKey(const Key('liquid_glass_tab_bar'))).height, 48.0);
  });
}
