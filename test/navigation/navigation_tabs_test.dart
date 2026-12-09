import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/navigation/navigation_tabs.dart';
import 'package:dsplay/utils/platform_detector.dart';

void main() {
  group('NavigationTab.resolveDefaultTab', () {
    test('offline prefers Downloads when available', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: true, hasLiveTv: false, preferredStartup: null),
        NavigationTabId.downloads,
      );
    });

    test('offline ignores an online-only preferred section', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: true, hasLiveTv: true, preferredStartup: NavigationTabId.liveTv),
        NavigationTabId.downloads,
      );
    });

    test('online honours the preferred section when it is visible', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: true, preferredStartup: NavigationTabId.liveTv),
        NavigationTabId.liveTv,
      );
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: false, preferredStartup: NavigationTabId.search),
        NavigationTabId.search,
      );
    });

    test('online falls back to Home when preferred Live TV is unavailable', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: false, preferredStartup: NavigationTabId.liveTv),
        NavigationTabId.discover,
      );
    });

    test('online defaults to Home when no preference is set', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: true, preferredStartup: null),
        NavigationTabId.discover,
      );
    });

    test('online falls back to Home when preferred Explore is unavailable', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: false, preferredStartup: NavigationTabId.explore),
        NavigationTabId.discover,
      );
      expect(
        NavigationTab.resolveDefaultTab(
          isOffline: false,
          hasLiveTv: false,
          hasExplore: true,
          preferredStartup: NavigationTabId.explore,
        ),
        NavigationTabId.explore,
      );
    });
  });

  group('NavigationTab.getVisibleTabs', () {
    test('hides Explore until a catalog source is connected', () {
      final without = NavigationTab.getVisibleTabs(isOffline: false);
      expect(without.map((tab) => tab.id), isNot(contains(NavigationTabId.explore)));

      final with_ = NavigationTab.getVisibleTabs(isOffline: false, hasExplore: true, hasLiveTv: true);
      final ids = with_.map((tab) => tab.id).toList();
      expect(ids, contains(NavigationTabId.explore));
      // Explore sits after Live TV, directly before Search.
      expect(ids.indexOf(NavigationTabId.explore), ids.indexOf(NavigationTabId.liveTv) + 1);
      expect(ids.indexOf(NavigationTabId.explore), ids.indexOf(NavigationTabId.search) - 1);
    });

    test('Explore is online-only', () {
      final offline = NavigationTab.getVisibleTabs(isOffline: true, hasExplore: true);
      expect(offline.map((tab) => tab.id), isNot(contains(NavigationTabId.explore)));
    });

    test('hides IPTV until a source exists and shows it online and offline when available', () {
      final withoutOnline = NavigationTab.getVisibleTabs(isOffline: false);
      expect(withoutOnline.map((tab) => tab.id), isNot(contains(NavigationTabId.iptv)));

      final withOnline = NavigationTab.getVisibleTabs(isOffline: false, hasIptv: true);
      final onlineIds = withOnline.map((tab) => tab.id).toList();
      expect(onlineIds, contains(NavigationTabId.iptv));
      expect(onlineIds.indexOf(NavigationTabId.iptv), onlineIds.indexOf(NavigationTabId.search) - 1);

      final withOffline = NavigationTab.getVisibleTabs(isOffline: true, hasIptv: true);
      expect(withOffline.map((tab) => tab.id), contains(NavigationTabId.iptv));

      expect(
        NavigationTab.resolveDefaultTab(
          isOffline: false,
          hasLiveTv: false,
          hasIptv: true,
          preferredStartup: NavigationTabId.iptv,
        ),
        NavigationTabId.iptv,
      );
      expect(
        NavigationTab.resolveDefaultTab(
          isOffline: false,
          hasLiveTv: false,
          hasIptv: false,
          preferredStartup: NavigationTabId.iptv,
        ),
        NavigationTabId.discover,
      );
    });

    test('hides Downloads on forced-TV online and offline, falling back cleanly offline', () async {
      await TvDetectionService.getInstance(forceTv: true);
      addTearDown(TvDetectionService.debugReset);

      expect(PlatformDetector.isTV(), isTrue);
      expect(PlatformDetector.isAppleTV(), isFalse);

      final onlineTabs = NavigationTab.getVisibleTabs(isOffline: false);
      expect(onlineTabs.map((tab) => tab.id), isNot(contains(NavigationTabId.downloads)));

      final offlineNoIptv = NavigationTab.getVisibleTabs(isOffline: true);
      expect(offlineNoIptv.map((tab) => tab.id), isNot(contains(NavigationTabId.downloads)));
      expect(
        NavigationTab.resolveDefaultTab(isOffline: true, hasLiveTv: false, preferredStartup: null),
        NavigationTabId.settings,
      );

      expect(
        NavigationTab.resolveDefaultTab(isOffline: true, hasLiveTv: false, hasIptv: true, preferredStartup: null),
        NavigationTabId.iptv,
      );
    });

    test('non-phone visible tabs omit standalone servers tab online and offline', () {
      final onlineTabs = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: true, hasIptv: true);
      expect(onlineTabs.map((tab) => tab.id), isNot(contains(NavigationTabId.servers)));

      final offlineTabs = NavigationTab.getVisibleTabs(isOffline: true, hasIptv: true);
      expect(offlineTabs.map((tab) => tab.id), isNot(contains(NavigationTabId.servers)));
    });
  });
}
