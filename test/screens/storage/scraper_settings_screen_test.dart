import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/focus/input_mode_tracker.dart';
import 'package:ttplay/i18n/strings.g.dart';
import 'package:ttplay/library/library_repository.dart';
import 'package:ttplay/library/library_scrape_runner.dart';
import 'package:ttplay/library/library_settings.dart';
import 'package:ttplay/library/scrapers/server_metadata_provider.dart';
import 'package:ttplay/screens/storage/scraper_settings_screen.dart';
import 'package:ttplay/services/credential_vault.dart';
import 'package:ttplay/session/app_session_controller.dart';
import 'package:ttplay/session/app_session_models.dart';
import 'package:ttplay/storage/mount_manager.dart';
import 'package:ttplay/storage/mount_registry.dart';
import 'package:ttplay/utils/platform_detector.dart';

import '../../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    TvDetectionService.debugSetAppleTVOverride(false);
    TvDetectionService.setForceTVSync(false);
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.setForceTVSync(false);
  });

  testWidgets('Guest uses the official metadata service and can save a preferred language', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final store = LibrarySettingsStore(db);
    final mounts = MountManager(MountRegistry(db));
    final repo = LibraryRepository(db);
    final runner = LibraryScrapeRunner(database: db, repository: repo, settings: store, mounts: mounts);
    final sessionController = AppSessionController(db: db, mountManager: mounts);
    sessionController.debugSetStateForTesting(mode: AppLoginMode.offline);

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      sessionController.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: InputModeTracker(
          child: MultiProvider(
            providers: [
              Provider<LibrarySettingsStore>.value(value: store),
              Provider<LibraryScrapeRunner>.value(value: runner),
              ChangeNotifierProvider<AppSessionController>.value(value: sessionController),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(
                        context,
                      ).push(MaterialPageRoute<void>(builder: (_) => const ScraperSettingsScreen())),
                      child: const Text('Open scraper'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open scraper'));
    await tester.pumpAndSettle();

    expect(find.byType(ScraperSettingsScreen), findsOneWidget);
    expect(find.text(t.storage.metadataServiceOfficial), findsOneWidget);
    expect(find.text('https://play.ttai.net'), findsOneWidget);
    expect(find.text(t.storage.tmdbKey), findsNothing);
    await tester.tap(find.text(t.storage.metadataLanguage));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ja-JP'));
    await tester.pumpAndSettle();
    expect((await store.loadScraper()).language, 'ja-JP');
  });

  testWidgets('Signed-in account with a legacy server still shows the official metadata endpoint', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final store = LibrarySettingsStore(db);
    final mounts = MountManager(MountRegistry(db));
    final repo = LibraryRepository(db);
    final sessionController = AppSessionController(db: db, mountManager: mounts);
    sessionController.debugSetStateForTesting(
      mode: AppLoginMode.selfHosted,
      selfHostedSession: SelfHostedSession(
        serverUrl: 'http://123.57.195.60:20001',
        username: 'alice',
        accessToken: 'tok',

        accountId: 'm1',
      ),
    );

    final runner = LibraryScrapeRunner(
      database: db,
      repository: repo,
      settings: store,
      resolveMetadataEndpoint: () async => ServerMetadataProvider.officialEndpoint(sessionController.selfHostedSession),
    );

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      sessionController.dispose();
      await mounts.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: InputModeTracker(
          child: MultiProvider(
            providers: [
              Provider<LibrarySettingsStore>.value(value: store),
              Provider<LibraryScrapeRunner>.value(value: runner),
              ChangeNotifierProvider<AppSessionController>.value(value: sessionController),
            ],
            child: const MaterialApp(home: ScraperSettingsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.storage.metadataServiceOfficial), findsOneWidget);
    expect(find.text('https://play.ttai.net'), findsOneWidget);
    expect(find.text('http://123.57.195.60:20001'), findsNothing);
    expect(find.text(t.storage.metadataServerTest), findsOneWidget);
    expect(find.text(t.storage.tmdbKey), findsNothing);
    expect(find.widgetWithText(FilledButton, t.common.save), findsNothing);
  });
}
