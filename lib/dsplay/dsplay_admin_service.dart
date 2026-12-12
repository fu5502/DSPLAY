import 'dsplay_api_client.dart';

class DSplayMountRecord {
  const DSplayMountRecord({
    required this.id,
    required this.name,
    required this.kind,
    required this.config,
    required this.hasSecret,
    required this.enabled,
    this.scanStatus,
    this.scanError,
    this.videoCount = 0,
    this.totalFileBytes = 0,
    this.matchedItemCount = 0,
  });

  final String id;
  final String name;
  final String kind; // local | smb | webdav | quark
  final Map<String, dynamic> config;
  final bool hasSecret;
  final bool enabled;
  final String? scanStatus;
  final String? scanError;
  final int videoCount;
  final int totalFileBytes;
  final int matchedItemCount;

  bool get isScanning => scanStatus == 'running';

  factory DSplayMountRecord.fromJson(Map<String, dynamic> json) {
    final scanState = dsplayMap(json['scan_state']);
    return DSplayMountRecord(
      id: dsplayString(json['id']) ?? '',
      name: dsplayString(json['name']) ?? '',
      kind: (dsplayString(json['kind']) ?? 'local').toLowerCase(),
      config: dsplayMap(json['config']) ?? const {},
      hasSecret: json['has_secret'] == true,
      enabled: json['enabled'] != false,
      scanStatus: dsplayString(scanState?['status']),
      scanError: dsplayString(scanState?['last_error']),
      videoCount: dsplayInt(json['video_count']) ?? 0,
      totalFileBytes: dsplayInt(json['total_file_bytes']) ?? 0,
      matchedItemCount: dsplayInt(json['matched_item_count']) ?? 0,
    );
  }
}

class DSplayHostDirItem {
  const DSplayHostDirItem({required this.name, required this.path});

  final String name;
  final String path;

  factory DSplayHostDirItem.fromJson(Map<String, dynamic> json) =>
      DSplayHostDirItem(name: dsplayString(json['name']) ?? '', path: dsplayString(json['path']) ?? '');
}

class DSplayHostBrowseResult {
  const DSplayHostBrowseResult({required this.current, this.parent, required this.dirs});

  final String current;
  final String? parent;
  final List<DSplayHostDirItem> dirs;

  factory DSplayHostBrowseResult.fromJson(Map<String, dynamic> json) => DSplayHostBrowseResult(
    current: dsplayString(json['current']) ?? '',
    parent: dsplayString(json['parent']),
    dirs: [for (final d in dsplayMapList(json['dirs'])) DSplayHostDirItem.fromJson(d)],
  );
}

class DSplayQuarkQrStart {
  const DSplayQuarkQrStart({
    required this.sessionId,
    required this.mode,
    required this.qrContent,
    required this.expiresAt,
  });

  final String sessionId;
  final String mode;
  final String qrContent;
  final int expiresAt;

  factory DSplayQuarkQrStart.fromJson(Map<String, dynamic> json) => DSplayQuarkQrStart(
    sessionId: dsplayString(json['session_id']) ?? '',
    mode: dsplayString(json['mode']) ?? 'pc',
    qrContent: dsplayString(json['qr_content']) ?? '',
    expiresAt: dsplayInt(json['expires_at']) ?? 0,
  );
}

class DSplayQuarkQrPoll {
  const DSplayQuarkQrPoll({required this.status, this.secret, this.message});

  final String status; // pending | scanned | confirmed | expired | error
  final String? secret;
  final String? message;

  factory DSplayQuarkQrPoll.fromJson(Map<String, dynamic> json) => DSplayQuarkQrPoll(
    status: (dsplayString(json['status']) ?? 'pending').toLowerCase(),
    secret: dsplayString(json['secret']),
    message: dsplayString(json['message']),
  );
}

class DSplayServerSettings {
  const DSplayServerSettings({
    this.serverName = '',
    this.tmdbApiKeySet = false,
    this.tmdbApiKeyMasked = '',
    this.tmdbApiBase = '',
    this.tmdbImageBase = '',
    this.metadataProxy = '',
    this.bangumiEnabled = false,
    this.bangumiApiBase = '',
    this.bangumiTokenSet = false,
    this.doubanEnabled = false,
    this.doubanApiBase = '',
    this.doubanCookieSet = false,
    this.anilistEnabled = false,
    this.anilistApiBase = '',
    this.imdbEnabled = false,
    this.imdbApiBase = '',
    this.tvdbEnabled = false,
    this.tvdbApiBase = '',
    this.tvdbApiKeySet = false,
    this.tvdbPinSet = false,
    this.allowPublicMetadata = false,
    this.allowFallbackMetadata = true,
    this.customRecognitionWords = '',
    this.proxyImages = true,
    this.scraperLang = 'zh-CN',
    this.preferNfo = false,
    this.watchedThreshold = 0.9,
    this.scanIntervalMin = 0,
    this.watchLocalFS = true,
  });

  final String serverName;
  final bool tmdbApiKeySet;
  final String tmdbApiKeyMasked;
  final String tmdbApiBase;
  final String tmdbImageBase;
  final String metadataProxy;
  final bool bangumiEnabled;
  final String bangumiApiBase;
  final bool bangumiTokenSet;
  final bool doubanEnabled;
  final String doubanApiBase;
  final bool doubanCookieSet;
  final bool anilistEnabled;
  final String anilistApiBase;
  final bool imdbEnabled;
  final String imdbApiBase;
  final bool tvdbEnabled;
  final String tvdbApiBase;
  final bool tvdbApiKeySet;
  final bool tvdbPinSet;
  final bool allowPublicMetadata;
  final bool allowFallbackMetadata;
  final String customRecognitionWords;
  final bool proxyImages;
  final String scraperLang;
  final bool preferNfo;
  final double watchedThreshold;
  final int scanIntervalMin;
  final bool watchLocalFS;

  factory DSplayServerSettings.fromJson(Map<String, dynamic> json) => DSplayServerSettings(
    serverName: dsplayString(json['server_name']) ?? '',
    tmdbApiKeySet: json['tmdb_api_key_set'] == true,
    tmdbApiKeyMasked: dsplayString(json['tmdb_api_key_masked']) ?? '',
    tmdbApiBase: dsplayString(json['tmdb_api_base']) ?? '',
    tmdbImageBase: dsplayString(json['tmdb_image_base']) ?? '',
    metadataProxy: dsplayString(json['metadata_proxy']) ?? '',
    bangumiEnabled: json['bangumi_enabled'] == true,
    bangumiApiBase: dsplayString(json['bangumi_api_base']) ?? '',
    bangumiTokenSet: json['bangumi_token_set'] == true,
    doubanEnabled: json['douban_enabled'] == true,
    doubanApiBase: dsplayString(json['douban_api_base']) ?? '',
    doubanCookieSet: json['douban_cookie_set'] == true,
    anilistEnabled: json['anilist_enabled'] == true,
    anilistApiBase: dsplayString(json['anilist_api_base']) ?? '',
    imdbEnabled: json['imdb_enabled'] == true,
    imdbApiBase: dsplayString(json['imdb_api_base']) ?? '',
    tvdbEnabled: json['tvdb_enabled'] == true,
    tvdbApiBase: dsplayString(json['tvdb_api_base']) ?? '',
    tvdbApiKeySet: json['tvdb_api_key_set'] == true,
    tvdbPinSet: json['tvdb_pin_set'] == true,
    allowPublicMetadata: json['allow_public_metadata'] == true,
    allowFallbackMetadata: json['allow_fallback_metadata'] != false,
    customRecognitionWords: (json['custom_recognition_words'] as String?) ?? '',
    proxyImages: json['proxy_images'] != false,
    scraperLang: dsplayString(json['scraper_lang']) ?? 'zh-CN',
    preferNfo: json['prefer_nfo'] == true,
    watchedThreshold: dsplayDouble(json['watched_threshold']) ?? 0.9,
    scanIntervalMin: dsplayInt(json['scan_interval_min']) ?? 0,
    watchLocalFS: json['watch_local_fs'] != false,
  );
}

class DSplayScanSnapshot {
  const DSplayScanSnapshot({
    required this.mountId,
    required this.mountName,
    required this.status,
    this.directoriesDone = 0,
    this.filesSeen = 0,
    this.videosFound = 0,
    this.currentPath = '',
    this.error,
  });

  final String mountId;
  final String mountName;
  final String status;
  final int directoriesDone;
  final int filesSeen;
  final int videosFound;
  final String currentPath;
  final String? error;

  factory DSplayScanSnapshot.fromJson(Map<String, dynamic> json) => DSplayScanSnapshot(
    mountId: dsplayString(json['mount_id']) ?? '',
    mountName: dsplayString(json['mount_name']) ?? '',
    status: dsplayString(json['status']) ?? 'idle',
    directoriesDone: dsplayInt(json['directories_done']) ?? 0,
    filesSeen: dsplayInt(json['files_seen']) ?? 0,
    videosFound: dsplayInt(json['videos_found']) ?? 0,
    currentPath: dsplayString(json['current_path']) ?? '',
    error: dsplayString(json['error']),
  );
}

class DSplayScrapeSnapshot {
  const DSplayScrapeSnapshot({
    this.status = 'idle',
    this.done = 0,
    this.total = 0,
    this.matched = 0,
    this.unmatched = 0,
    this.title,
    this.message,
  });

  final String status;
  final int done;
  final int total;
  final int matched;
  final int unmatched;
  final String? title;
  final String? message;

  bool get isRunning => status == 'running';

  factory DSplayScrapeSnapshot.fromJson(Map<String, dynamic> json) => DSplayScrapeSnapshot(
    status: dsplayString(json['status']) ?? 'idle',
    done: dsplayInt(json['done']) ?? 0,
    total: dsplayInt(json['total']) ?? 0,
    matched: dsplayInt(json['matched']) ?? 0,
    unmatched: dsplayInt(json['unmatched']) ?? 0,
    title: dsplayString(json['title']),
    message: dsplayString(json['message']),
  );
}

class DSplayTaskStatus {
  const DSplayTaskStatus({
    this.scans = const [],
    this.scrape = const DSplayScrapeSnapshot(),
    this.pendingScrape = 0,
    this.unmatchedCount = 0,
  });

  final List<DSplayScanSnapshot> scans;
  final DSplayScrapeSnapshot scrape;
  final int pendingScrape;
  final int unmatchedCount;

  factory DSplayTaskStatus.fromJson(Map<String, dynamic> json) => DSplayTaskStatus(
    scans: [for (final s in dsplayMapList(json['scans'])) DSplayScanSnapshot.fromJson(s)],
    scrape: DSplayScrapeSnapshot.fromJson(dsplayMap(json['scrape']) ?? const {}),
    pendingScrape: dsplayInt(json['pending_scrape']) ?? 0,
    unmatchedCount: dsplayInt(json['unmatched_count']) ?? 0,
  );
}

class DSplayScrapeCandidate {
  const DSplayScrapeCandidate({
    required this.source,
    required this.id,
    required this.title,
    this.originalTitle,
    this.year,
    this.summary,
    this.posterPath,
  });

  final String source;
  final String id;
  final String title;
  final String? originalTitle;
  final int? year;
  final String? summary;
  final String? posterPath;

  factory DSplayScrapeCandidate.fromJson(Map<String, dynamic> json) => DSplayScrapeCandidate(
    source: (dsplayString(json['source']) ?? 'tmdb').toLowerCase(),
    id: dsplayString(json['id']) ?? '${dsplayInt(json['id']) ?? ''}',
    title: dsplayString(json['title']) ?? '',
    originalTitle: dsplayString(json['original_title']),
    year: dsplayInt(json['year']),
    summary: dsplayString(json['summary']),
    posterPath: dsplayString(json['poster_path']),
  );
}

class DSplayEditableItem {
  const DSplayEditableItem({
    required this.id,
    required this.kind,
    required this.title,
    this.originalTitle,
    this.year,
    this.libraryType,
    this.summary,
    this.tagline,
    this.studio,
    this.rating,
    this.locked = false,
    this.sampleFilePath,
  });

  final String id;
  final String kind;
  final String title;
  final String? originalTitle;
  final int? year;
  final String? libraryType;
  final String? summary;
  final String? tagline;
  final String? studio;
  final double? rating;
  final bool locked;
  final String? sampleFilePath;
}

class DSplayTestResult {
  const DSplayTestResult({required this.ok, this.latencyMs, this.message, this.serverName, this.detectedKind});

  final bool ok;
  final int? latencyMs;
  final String? message;
  final String? serverName;
  final String? detectedKind;

  factory DSplayTestResult.fromJson(Map<String, dynamic> json) => DSplayTestResult(
    ok: json['ok'] == true,
    latencyMs: dsplayInt(json['latency_ms']),
    message: dsplayString(json['message']),
    serverName: dsplayString(json['server_name']),
    detectedKind: dsplayString(json['detected_kind']),
  );
}

/// Server-authoritative administration client for a self-hosted `dsplay-server`.
class DSplayAdminService {
  DSplayAdminService(this.api);

  final DSplayApiClient api;

  // ─── Mounts & Host FS & Quark QR ───────────────────────────────────────

  Future<List<DSplayMountRecord>> listMounts() async {
    final resp = await api.getJson('/api/v1/mounts');
    return [for (final m in dsplayMapList(resp['mounts'])) DSplayMountRecord.fromJson(m)];
  }

  Future<DSplayMountRecord> createMount({
    required String name,
    required String kind,
    required Map<String, dynamic> config,
    Map<String, String> secrets = const {},
    bool enabled = true,
    bool autoScan = true,
  }) async {
    final resp = await api.postJson(
      '/api/v1/mounts',
      body: {
        'name': name,
        'kind': kind,
        'config': config,
        if (secrets.isNotEmpty) 'secrets': secrets,
        'enabled': enabled,
        'auto_scan': autoScan,
      },
    );
    return DSplayMountRecord.fromJson(dsplayMap(resp['mount']) ?? const {});
  }

  Future<DSplayMountRecord> updateMount(
    String id, {
    String? name,
    Map<String, dynamic>? config,
    Map<String, String>? secrets,
    bool? enabled,
  }) async {
    final resp = await api.putJson(
      '/api/v1/mounts/${Uri.encodeComponent(id)}',
      body: {
        'name': ?name,
        'config': ?config,
        if (secrets != null && secrets.isNotEmpty) 'secrets': secrets,
        'enabled': ?enabled,
      },
    );
    return DSplayMountRecord.fromJson(dsplayMap(resp['mount']) ?? const {});
  }

  Future<void> deleteMount(String id) async {
    await api.deleteJson('/api/v1/mounts/${Uri.encodeComponent(id)}');
  }

  Future<void> testMount({
    String? id,
    required String kind,
    required Map<String, dynamic> config,
    Map<String, String> secrets = const {},
  }) async {
    await api.postJson(
      '/api/v1/mounts/test',
      body: {
        if (id != null && id.isNotEmpty) 'id': id,
        'kind': kind,
        'config': config,
        if (secrets.isNotEmpty) 'secrets': secrets,
      },
    );
  }

  Future<void> scanMount(String id, {bool full = false}) async {
    await api.postJson('/api/v1/mounts/${Uri.encodeComponent(id)}/scan', query: {if (full) 'full': '1'});
  }

  Future<void> cancelScanMount(String id) async {
    await api.postJson('/api/v1/mounts/${Uri.encodeComponent(id)}/cancel-scan');
  }

  Future<DSplayHostBrowseResult> browseHostFs([String path = '']) async {
    final resp = await api.getJson('/api/v1/fs/browse', query: {if (path.trim().isNotEmpty) 'path': path.trim()});
    return DSplayHostBrowseResult.fromJson(resp);
  }

  Future<DSplayQuarkQrStart> startQuarkQr({String mode = 'pc'}) async {
    final resp = await api.postJson('/api/v1/quark/qr/start', body: {'mode': mode});
    return DSplayQuarkQrStart.fromJson(resp);
  }

  Future<DSplayQuarkQrPoll> pollQuarkQr(String sessionId) async {
    final resp = await api.getJson('/api/v1/quark/qr/poll', query: {'session_id': sessionId});
    return DSplayQuarkQrPoll.fromJson(resp);
  }

  // ─── Tasks & Scraper Settings ──────────────────────────────────────────

  Future<DSplayTaskStatus> fetchTaskStatus() async {
    final resp = await api.getJson('/api/v1/tasks/status');
    return DSplayTaskStatus.fromJson(dsplayMap(resp['status']) ?? const {});
  }

  Future<void> triggerScanAll({bool full = false}) async {
    await api.postJson('/api/v1/tasks/scan-all', query: {if (full) 'full': '1'});
  }

  Future<void> triggerScrape({bool retryUnmatched = false, bool refreshAll = false}) async {
    await api.postJson(
      '/api/v1/tasks/scrape',
      query: {if (retryUnmatched) 'retry_unmatched': '1', if (refreshAll) 'refresh_all': '1'},
    );
  }

  Future<DSplayServerSettings> fetchSettings() async {
    final resp = await api.getJson('/api/v1/settings');
    return DSplayServerSettings.fromJson(dsplayMap(resp['settings']) ?? const {});
  }

  Future<DSplayServerSettings> updateSettings(Map<String, dynamic> patch) async {
    final resp = await api.putJson('/api/v1/settings', body: patch);
    return DSplayServerSettings.fromJson(dsplayMap(resp['settings']) ?? const {});
  }

  Future<DSplayTestResult> testTmdb({String? tmdbApiKey, String? tmdbApiBase, String? metadataProxy}) async {
    final resp = await api.postJson(
      '/api/v1/settings/test-tmdb',
      body: {
        if (tmdbApiKey != null && tmdbApiKey.trim().isNotEmpty) 'tmdb_api_key': tmdbApiKey.trim(),
        if (tmdbApiBase != null) 'tmdb_api_base': tmdbApiBase.trim(),
        if (metadataProxy != null) 'metadata_proxy': metadataProxy.trim(),
      },
    );
    return DSplayTestResult.fromJson(resp);
  }

  Future<DSplayTestResult> testProvider(
    String provider, {
    String? apiKey,
    String? pin,
    String? token,
    String? cookie,
    String? apiBase,
    String? metadataProxy,
  }) async {
    final resp = await api.postJson(
      '/api/v1/settings/test-provider',
      body: {
        'provider': provider,
        if (apiKey != null && apiKey.trim().isNotEmpty) 'api_key': apiKey.trim(),
        if (pin != null && pin.trim().isNotEmpty) 'pin': pin.trim(),
        if (token != null && token.trim().isNotEmpty) 'token': token.trim(),
        if (cookie != null && cookie.trim().isNotEmpty) 'cookie': cookie.trim(),
        if (apiBase != null) 'api_base': apiBase.trim(),
        if (metadataProxy != null) 'metadata_proxy': metadataProxy.trim(),
      },
    );
    return DSplayTestResult.fromJson(resp);
  }

  Future<int> clearMetadataCache({String scope = 'all'}) async {
    final resp = await api.postJson('/api/v1/settings/clear-cache', body: {'scope': scope});
    return dsplayInt(resp['deleted']) ?? 0;
  }

  // ─── Item Match, Unmatch & Metadata ────────────────────────────────────

  Future<List<DSplayScrapeCandidate>> searchScrapeCandidates({
    required String query,
    required bool asShow,
    int? year,
    String provider = 'all',
    bool refresh = false,
  }) async {
    final resp = await api.getJson(
      '/api/v1/scrape/search',
      query: {
        'q': query.trim(),
        'kind': asShow ? 'show' : 'movie',
        if (year != null && year > 0) 'year': '$year',
        if (provider.isNotEmpty && provider != 'all') 'provider': provider,
        if (refresh) 'refresh': '1',
      },
    );
    return [for (final r in dsplayMapList(resp['results'])) DSplayScrapeCandidate.fromJson(r)];
  }

  Future<void> applyManualMatch(
    String itemId, {
    required String provider,
    required String externalId,
    required bool asShow,
    String? libraryType,
  }) async {
    await api.postJson(
      '/api/v1/items/${Uri.encodeComponent(itemId)}/match',
      body: {
        'provider': provider,
        'external_id': externalId,
        'as_show': asShow,
        if (libraryType != null && libraryType.isNotEmpty) 'library_type': libraryType,
      },
    );
  }

  Future<void> unmatchItem(String itemId) async {
    await api.postJson('/api/v1/items/${Uri.encodeComponent(itemId)}/unmatch');
  }

  Future<DSplayEditableItem?> fetchEditableItem(String itemId) async {
    final resp = await api.getJson('/api/v1/items/${Uri.encodeComponent(itemId)}');
    final detail = dsplayMap(resp['detail']);
    final item = dsplayMap(detail?['item']);
    if (item == null) return null;
    final files = dsplayMapList(detail?['files']);
    return DSplayEditableItem(
      id: '${dsplayInt(item['id']) ?? dsplayString(item['id']) ?? itemId}',
      kind: dsplayString(item['kind']) ?? 'movie',
      title: dsplayString(item['title']) ?? '',
      originalTitle: dsplayString(item['original_title']),
      year: dsplayInt(item['year']),
      libraryType: dsplayString(item['library_type']),
      summary: dsplayString(item['summary']),
      tagline: dsplayString(item['tagline']),
      studio: dsplayString(item['studio']),
      rating: dsplayDouble(item['rating']),
      locked: item['locked'] == true,
      sampleFilePath: files.isEmpty ? null : dsplayString(files.first['path']),
    );
  }

  Future<void> updateItemMetadata(String itemId, Map<String, dynamic> patch) async {
    await api.putJson('/api/v1/items/${Uri.encodeComponent(itemId)}/metadata', body: patch);
  }

  Future<void> refreshItemMetadata(String itemId) async {
    await api.postJson('/api/v1/items/${Uri.encodeComponent(itemId)}/refresh');
  }

  // ─── External Emby / Jellyfin Servers ──────────────────────────────────

  Future<List<DSplayExternalServerSummary>> listExternalServers() => api.fetchExternalServers();

  Future<DSplayTestResult> testExternalServer(Map<String, dynamic> payload) async {
    final resp = await api.postJson('/api/v1/ext-servers/test', body: payload);
    return DSplayTestResult.fromJson(resp);
  }

  Future<DSplayExternalServerSummary> createExternalServer(Map<String, dynamic> payload) async {
    final resp = await api.postJson('/api/v1/ext-servers', body: payload);
    return DSplayExternalServerSummary.fromJson(dsplayMap(resp['server']) ?? const {});
  }

  Future<DSplayExternalServerSummary> updateExternalServer(String id, Map<String, dynamic> payload) async {
    final resp = await api.putJson('/api/v1/ext-servers/${Uri.encodeComponent(id)}', body: payload);
    return DSplayExternalServerSummary.fromJson(dsplayMap(resp['server']) ?? const {});
  }

  Future<void> deleteExternalServer(String id) async {
    await api.deleteJson('/api/v1/ext-servers/${Uri.encodeComponent(id)}');
  }
}
