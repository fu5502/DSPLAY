import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../dsplay/dsplay_session_binder.dart';
import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../library/library_scan_service.dart';
import '../../library/library_scrape_runner.dart';
import '../../library/library_settings.dart';
import '../../library/scrapers/scraped_metadata.dart';
import '../../library/scrapers/server_metadata_provider.dart';
import '../../utils/dialogs.dart';
import '../../theme/mono_tokens.dart';
import '../../theme/v3_surfaces.dart';
import '../../utils/platform_detector.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/desktop_top_bar.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/focusable_list_tile.dart';
import 'mounts_screen.dart';

/// Official metadata service status and preferred language for this library.
class ScraperSettingsScreen extends StatefulWidget {
  const ScraperSettingsScreen({super.key});

  @override
  State<ScraperSettingsScreen> createState() => _ScraperSettingsScreenState();
}

class _ScraperSettingsScreenState extends State<ScraperSettingsScreen> {
  static const List<String> _languages = ['zh-CN', 'zh-TW', 'zh-HK', 'en-US', 'ja-JP', 'ko-KR'];

  String _language = ScraperSettings.defaultLanguage;
  ScraperSettings _scraper = const ScraperSettings();
  bool _loaded = false;
  ({bool ok, String message})? _testResult;
  bool _testing = false;

  String _endpointUrl = ServerMetadataProvider.defaultOfficialMetadataUrl;
  List<String> _enabledProviders = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  T? _maybeRead<T>() {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final store = _maybeRead<LibrarySettingsStore>();
    final runner = _maybeRead<LibraryScrapeRunner>();

    final settings = store != null ? await store.loadScraper() : const ScraperSettings();
    var endpointUrl = ServerMetadataProvider.defaultOfficialMetadataUrl;
    if (runner != null) {
      final resolved = await runner.resolveActiveMetadataEndpoint();
      endpointUrl = resolved.serverUrl;
    }

    if (!mounted) return;
    setState(() {
      _language = settings.language;
      _scraper = settings;
      _endpointUrl = endpointUrl;
      _loaded = true;
    });
  }

  Future<void> _testServerConnection() async {
    if (_testing) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });

    final runner = _maybeRead<LibraryScrapeRunner>();
    ({bool ok, String message}) result;
    var providers = _enabledProviders;
    try {
      final res = runner != null
          ? await runner.checkMetadataServerConnection()
          : (
              serverUrl: _endpointUrl,
              isOfficial: true,
              config: await ServerMetadataProvider.fetchConfig(serverUrl: _endpointUrl),
            );
      if (mounted) {
        setState(() {
          _endpointUrl = res.serverUrl;
        });
      }
      final cfg = res.config;
      providers = cfg.enabledProviders;
      if (cfg.tmdbConfigured) {
        result = (
          ok: true,
          message: t.storage.metadataServerTestOk(
            works: cfg.cachedWorks,
            seasons: cfg.cachedSeasons,
            people: cfg.cachedPeople,
          ),
        );
      } else {
        result = (ok: false, message: t.storage.metadataServerTestNoKey);
      }
    } on ScrapeException catch (e) {
      result = (ok: false, message: t.storage.tmdbTestFailed(message: e.message));
    } catch (e) {
      result = (ok: false, message: t.storage.tmdbTestFailed(message: '$e'));
    }

    if (mounted) {
      setState(() {
        _testing = false;
        _enabledProviders = providers;
        _testResult = result;
      });
    }
  }

  Future<void> _pickLanguage() async {
    final picked = await showOptionPickerDialog<String>(
      context,
      title: t.storage.metadataLanguage,
      options: [
        for (final code in _languages)
          (icon: code == _language ? Symbols.check_rounded : null, label: code, value: code),
      ],
    );
    if (picked == null || picked == _language || !mounted) return;
    final scans = _maybeRead<LibraryScanService>();
    await _maybeRead<LibrarySettingsStore>()?.setScraperLanguage(picked);
    if (mounted) setState(() => _language = picked);
    if (scans != null) unawaited(scans.scrapeLibrary(retryUnmatched: true, restart: true));
  }

  Future<void> _openMetadataServerDialog() async {
    final selection = await showDialog<({String url, String token})>(
      context: context,
      builder: (_) =>
          _MetadataServerDialog(initialUrl: _scraper.metadataServerUrl, initialToken: _scraper.metadataAccessToken),
    );
    if (selection == null || !mounted) return;
    await _applyMetadataServer(url: selection.url, token: selection.token);
  }

  Future<void> _applyMetadataServer({required String url, required String token}) async {
    final store = _maybeRead<LibrarySettingsStore>();
    if (store == null) return;
    final current = await store.loadScraper();
    await store.saveScraper(current.copyWith(metadataServerUrl: url, metadataAccessToken: token));
    await _maybeRead<DSplaySessionBinder>()?.refreshMetadataEndpoint();
    await _load();
    if (!mounted) return;
    showSuccessSnackBar(context, t.storage.metadataServerSaved);
    unawaited(_testServerConnection());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tTokens = maybeTokens(context);
    final usingOfficial = ServerMetadataProvider.sameServer(
      _endpointUrl,
      ServerMetadataProvider.defaultOfficialMetadataUrl,
    );
    return Scaffold(
      appBar: DesktopTopBarScope.isActive(context) ? null : AppBar(title: Text(t.storage.scraperSettings)),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: storageContentMaxWidth),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: tTokens?.outline ?? colorScheme.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AppIcon(Symbols.cloud_done_rounded, size: 22, color: colorScheme.primary),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    t.storage.metadataServiceTitle,
                                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                V3StatusPill(label: '在线引擎', color: tTokens?.good ?? const Color(0xFF34D399)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              usingOfficial ? t.storage.metadataServiceOfficial : t.storage.metadataServiceCustom,
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                            ),
                            if (_endpointUrl.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                _endpointUrl,
                                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                              ),
                            ],
                            if (_enabledProviders.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final p in _enabledProviders)
                                    Chip(label: Text(p.toUpperCase()), visualDensity: VisualDensity.compact),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              usingOfficial ? t.storage.metadataServiceManagedHint : t.storage.metadataServerHint,
                              style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FocusableButton(
                                  autofocus: PlatformDetector.isTV(),
                                  onPressed: _testing ? null : _testServerConnection,
                                  child: OutlinedButton.icon(
                                    onPressed: _testing ? null : _testServerConnection,
                                    icon: _testing
                                        ? const SizedBox.square(
                                            dimension: 16,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const AppIcon(Symbols.network_check_rounded, size: 18),
                                    label: Text(t.storage.metadataServerTest),
                                  ),
                                ),
                                FocusableButton(
                                  onPressed: _openMetadataServerDialog,
                                  child: OutlinedButton.icon(
                                    onPressed: _openMetadataServerDialog,
                                    icon: const AppIcon(Symbols.dns_rounded, size: 18),
                                    label: Text(t.storage.metadataServerTitle),
                                  ),
                                ),
                              ],
                            ),
                            if (_testResult case final result?) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: result.ok ? colorScheme.primaryContainer : colorScheme.errorContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    AppIcon(
                                      result.ok ? Symbols.check_circle_rounded : Symbols.error_outline_rounded,
                                      size: 18,
                                      color: result.ok ? colorScheme.onPrimaryContainer : colorScheme.onErrorContainer,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        result.message,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: result.ok
                                              ? colorScheme.onPrimaryContainer
                                              : colorScheme.onErrorContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    FocusableListTile(
                      leading: const AppIcon(Symbols.translate_rounded),
                      title: Text(t.storage.metadataLanguage),
                      subtitle: Text(_language),
                      trailing: const AppIcon(Symbols.chevron_right_rounded),
                      onTap: _pickLanguage,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Lets the user point metadata scraping at a self-hosted `media_library`
/// server, or clear the address to fall back to the official service.
class _MetadataServerDialog extends StatefulWidget {
  const _MetadataServerDialog({required this.initialUrl, required this.initialToken});

  final String initialUrl;
  final String initialToken;

  @override
  State<_MetadataServerDialog> createState() => _MetadataServerDialogState();
}

class _MetadataServerDialogState extends State<_MetadataServerDialog> {
  late final TextEditingController _url = TextEditingController(text: widget.initialUrl);
  late final TextEditingController _token = TextEditingController(text: widget.initialToken);
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  static bool _isValidUrl(String raw) {
    final uri = Uri.tryParse(raw);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
  }

  void _save() {
    final url = _url.text.trim();
    if (url.isNotEmpty && !_isValidUrl(url)) {
      setState(() => _error = t.storage.metadataServerInvalidUrl);
      return;
    }
    Navigator.of(context).pop((url: url, token: _token.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AlertDialog(
      title: Text(t.storage.metadataServerTitle),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FocusableTextFormField(
                controller: _url,
                autofocus: true,
                tvTextInputAutoOpenBehavior: deferredUrlFieldAutoOpen,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: t.storage.metadataServerUrl,
                  hintText: 'https://metadata.example.com',
                  prefixIcon: const AppIcon(Symbols.link_rounded, fill: 1),
                ),
              ),
              const SizedBox(height: 12),
              FocusableTextFormField(
                controller: _token,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: t.storage.metadataServerToken,
                  helperText: t.storage.metadataServerOfficialTokenHint,
                  helperMaxLines: 3,
                  prefixIcon: const AppIcon(Symbols.key_rounded, fill: 1),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t.storage.metadataServerHint,
                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    AppIcon(Symbols.error_outline_rounded, size: 18, color: colorScheme.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(error, style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.error)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        DialogActionButton(
          onPressed: () => Navigator.of(context).pop((url: '', token: '')),
          label: t.storage.metadataServerUseOfficial,
        ),
        DialogActionButton(onPressed: () => Navigator.of(context).pop(), label: t.common.cancel),
        DialogActionButton(onPressed: _save, label: t.common.save, isPrimary: true),
      ],
    );
  }
}
