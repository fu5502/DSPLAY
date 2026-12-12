import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../connection/connection.dart';
import '../../connection/connection_registry.dart';
import '../../i18n/strings.g.dart';
import '../../library/local_library_client.dart';
import '../../media/ids.dart';
import '../../media/library_genre.dart';
import '../../media/media_backend.dart';
import '../../media/media_library.dart';
import '../../mixins/mounted_set_state_mixin.dart';
import '../../mixins/refreshable.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../profiles/profile_connection.dart';
import '../../profiles/profile_connection_registry.dart';
import '../../providers/hidden_libraries_provider.dart';
import '../../providers/libraries_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../services/media_list_playback_launcher.dart';
import '../../theme/mono_tokens.dart';
import '../../theme/v3_surfaces.dart';
import '../../dsplay/dsplay_external_server_client.dart';
import '../../dsplay/dsplay_server_client.dart';
import '../../dsplay/dsplay_session_binder.dart';
import '../../utils/global_key_utils.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/backend_badge.dart';
import '../../widgets/overlay_sheet.dart';
import '../libraries/libraries_screen.dart';
import '../libraries/state_messages.dart';
import '../libraries/tabs/library_browse_tab.dart';
import '../libraries/tabs/library_collections_tab.dart';
import '../libraries/tabs/library_genres_tab.dart';
import '../libraries/tabs/library_playlists_tab.dart';
import '../libraries/tabs/library_recommended_tab.dart';
import '../profile/profile_detail_screen.dart';
import '../settings/add_connection_screen.dart';
import '../settings/restored_server_connections.dart';
import '../storage/storage_visuals.dart';

class _ServerEntry {
  final String serverId;
  final String name;
  final MediaBackend backend;
  final bool isOnline;
  final List<MediaLibrary> libraries;

  const _ServerEntry({
    required this.serverId,
    required this.name,
    required this.backend,
    required this.isOnline,
    required this.libraries,
  });
}

/// Phone-only external media servers screen (`服务器` tab).
class PhoneServersScreen extends StatefulWidget {
  const PhoneServersScreen({super.key});

  @override
  State<PhoneServersScreen> createState() => PhoneServersScreenState();
}

class PhoneServersScreenState extends State<PhoneServersScreen>
    with Refreshable, ManualRefreshable, FocusableTab, MountedSetStateMixin {
  List<Connection> _connections = const [];
  Set<String> _profileConnectionIds = const {};
  String? _boundProfileId;
  bool _hasConnectionRegistry = false;
  StreamSubscription<List<Connection>>? _connSub;
  StreamSubscription<List<ProfileConnection>>? _profileConnSub;
  bool _isRefreshing = false;

  bool get _hasProfileRegistryScope => _hasConnectionRegistry && _boundProfileId != null && _profileConnSub != null;

  @override
  void initState() {
    super.initState();
    try {
      final registry = context.read<ConnectionRegistry>();
      _hasConnectionRegistry = true;
      _connSub = registry.watchConnections().listen(
        (list) => setStateIfMounted(() => _connections = list),
        onError: (Object _) {},
      );
    } on ProviderNotFoundException {
      _hasConnectionRegistry = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ActiveProfileProvider? activeProfiles;
    try {
      activeProfiles = context.watch<ActiveProfileProvider?>();
    } on ProviderNotFoundException {
      activeProfiles = null;
    }
    final profileId = activeProfiles?.activeId;
    if (profileId == _boundProfileId) return;
    _boundProfileId = profileId;
    unawaited(_profileConnSub?.cancel());
    _profileConnSub = null;
    if (profileId == null || profileId.isEmpty) {
      if (_profileConnectionIds.isNotEmpty) {
        setStateIfMounted(() => _profileConnectionIds = const {});
      }
      return;
    }
    try {
      final profileConnections = context.read<ProfileConnectionRegistry>();
      _profileConnSub = profileConnections
          .watchForProfile(profileId)
          .listen(
            (rows) => setStateIfMounted(() {
              _profileConnectionIds = {for (final r in rows) r.connectionId};
            }),
            onError: (Object _) {},
          );
    } on ProviderNotFoundException {
      // Optional in isolated widget tests.
    }
  }

  @override
  void dispose() {
    unawaited(_connSub?.cancel());
    unawaited(_profileConnSub?.cancel());
    super.dispose();
  }

  @override
  void refresh() {
    unawaited(context.read<LibrariesProvider>().refresh());
  }

  @override
  Future<void> manualRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      final multiServer = context.read<MultiServerProvider>();
      await multiServer.checkServerHealth();
      if (!mounted) return;
      await context.read<LibrariesProvider>().refresh();
    } finally {
      setStateIfMounted(() => _isRefreshing = false);
    }
  }

  @override
  void focusActiveTabIfReady() {}

  void openServerByLibraryKey(String libraryGlobalKey) {
    final parsed = parseGlobalKey(libraryGlobalKey);
    if (parsed == null) return;
    final entries = _resolveServers(context);
    final match = entries.where((e) => e.serverId == parsed.serverId.toString()).firstOrNull;
    if (match == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhoneServerLibrariesScreen(
          serverId: match.serverId,
          serverName: match.name,
          backend: match.backend,
          initialLibraryGlobalKey: libraryGlobalKey,
        ),
      ),
    );
  }

  List<_ServerEntry> _resolveServers(BuildContext context) {
    final multiServer = context.watch<MultiServerProvider>();
    final serverManager = multiServer.serverManager;
    final librariesProvider = context.watch<LibrariesProvider>();
    final hiddenKeys = context.watch<HiddenLibrariesProvider>().hiddenLibraryKeys;

    final sources = <String, ({String name, MediaBackend backend})>{
      for (final conn in _connections.whereType<JellyfinConnection>())
        if (_profileConnectionIds.contains(conn.id) && conn.serverMachineId.isNotEmpty)
          conn.serverMachineId: (name: conn.serverName, backend: conn.backend),
    };

    for (final conn in _connections.whereType<PlexAccountConnection>()) {
      if (!_profileConnectionIds.contains(conn.id)) continue;
      for (final server in conn.servers) {
        if (server.clientIdentifier.isNotEmpty) {
          sources.putIfAbsent(server.clientIdentifier, () => (name: server.name, backend: MediaBackend.plex));
        }
      }
    }

    DSplaySessionBinder? binder;
    try {
      binder = context.watch<DSplaySessionBinder?>();
    } on ProviderNotFoundException {
      binder = null;
    }
    final mirroredExternals = binder?.cloudMountMirror?.lastExternalConnections ?? const <JellyfinConnection>[];
    for (final conn in mirroredExternals) {
      if (conn.serverMachineId.isNotEmpty) {
        sources.putIfAbsent(conn.serverMachineId, () => (name: conn.serverName, backend: conn.backend));
      }
    }

    for (final serverId in serverManager.selfHostedServerIds) {
      if (serverId == LocalLibraryClient.localServerId || serverId == DSplayServerClient.primaryServerId) {
        continue;
      }
      if (!serverManager.isServerOnline(ServerId(serverId))) continue;
      final client = multiServer.getClientForServer(ServerId(serverId));
      if (client == null) continue;
      sources.putIfAbsent(serverId, () => (name: client.serverName ?? serverId, backend: client.backend));
    }

    if (!_hasProfileRegistryScope) {
      for (final serverId in multiServer.serverIds) {
        if (serverId == LocalLibraryClient.localServerId || serverId == DSplayServerClient.primaryServerId) {
          continue;
        }
        final client = multiServer.getClientForServer(ServerId(serverId));
        if (client == null) continue;
        sources.putIfAbsent(serverId, () => (name: client.serverName ?? serverId, backend: client.backend));
      }
    }

    final libsByServer = <String, List<MediaLibrary>>{};
    for (final lib in librariesProvider.libraries) {
      final serverId = lib.serverId;
      if (serverId == null ||
          serverId == LocalLibraryClient.localServerId ||
          serverId == DSplayServerClient.primaryServerId) {
        continue;
      }
      if (_hasProfileRegistryScope &&
          lib.backend.usesMediaBrowserApi &&
          !DSplayExternalServerClient.isExternalServerId(serverId) &&
          !serverManager.isSelfHostedServer(serverId) &&
          !sources.containsKey(serverId)) {
        continue;
      }
      if (serverManager.isSelfHostedServer(serverId) && !serverManager.isServerOnline(ServerId(serverId))) {
        continue;
      }
      sources.putIfAbsent(serverId, () => (name: lib.serverName ?? serverId, backend: lib.backend));
      if (!hiddenKeys.contains(lib.globalKey)) {
        (libsByServer[serverId] ??= []).add(lib);
      }
    }

    return [
      for (final entry in sources.entries)
        _ServerEntry(
          serverId: entry.key,
          name: entry.value.name,
          backend: entry.value.backend,
          isOnline: multiServer.isServerOnline(ServerId(entry.key)),
          libraries: libsByServer[entry.key] ?? const [],
        ),
    ];
  }

  Future<void> _openAddServer() async {
    Profile? activeProfile;
    try {
      activeProfile = context.read<ActiveProfileProvider?>()?.active;
    } on ProviderNotFoundException {
      activeProfile = null;
    }

    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddConnectionScreen(targetProfile: activeProfile, mediaBrowserOnly: true),
      ),
    );
    if (added == true && mounted) {
      unawaited(context.read<LibrariesProvider>().refresh());
    }
  }

  Future<void> _openManageServers() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ServerConnectionsScreen()));
    if (mounted) unawaited(context.read<LibrariesProvider>().refresh());
  }

  @override
  Widget build(BuildContext context) {
    final servers = _resolveServers(context);
    final restored = RestoredServerConnections(profile: context.watch<ActiveProfileProvider?>()?.active);
    final theme = Theme.of(context);
    final tTokens = tokens(context);

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: const Text('服务器'),
        actions: [
          if (servers.isNotEmpty) ...[
            IconButton(
              tooltip: '管理服务器',
              icon: const AppIcon(Symbols.tune_rounded, size: 20),
              onPressed: () => unawaited(_openManageServers()),
            ),
            IconButton(
              tooltip: t.common.refresh,
              icon: _isRefreshing
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const AppIcon(Symbols.refresh_rounded, size: 20),
              onPressed: _isRefreshing ? null : manualRefresh,
            ),
            IconButton(
              tooltip: '添加外部服务器',
              icon: const AppIcon(Symbols.add_rounded, size: 22),
              onPressed: () => unawaited(_openAddServer()),
            ),
          ],
        ],
      ),
      body: servers.isEmpty
          ? CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: restored),
                ),
                SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState(context, theme, tTokens)),
              ],
            )
          : RefreshIndicator(
              onRefresh: manualRefresh,
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  restored,
                  for (var i = 0; i < servers.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _ServerCard(
                      entry: servers[i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PhoneServerLibrariesScreen(
                            serverId: servers[i].serverId,
                            serverName: servers[i].name,
                            backend: servers[i].backend,
                          ),
                        ),
                      ),
                      onOpenLibrary: (lib) => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PhoneServerLibrariesScreen(
                            serverId: servers[i].serverId,
                            serverName: servers[i].name,
                            backend: servers[i].backend,
                            initialLibraryGlobalKey: lib.globalKey,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ThemeData theme, MonoTokens tTokens) {
    return Stack(
      children: [
        const Positioned.fill(child: V3AmbientGlow(alignment: Alignment(0, -0.3), radius: 0.85, opacity: 0.14)),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: tTokens.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tTokens.accentBorder),
                    boxShadow: [
                      BoxShadow(color: tTokens.accent.withValues(alpha: 0.18), blurRadius: 22),
                    ],
                  ),
                  child: Center(child: AppIcon(Symbols.dns_rounded, size: 36, color: tTokens.accent)),
                ),
                const SizedBox(height: 20),
                Text(
                  '暂未添加媒体服务器',
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  '支持连接 Emby / Jellyfin 等媒体服务器',
                  style: theme.textTheme.bodyMedium?.copyWith(color: tTokens.textMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => unawaited(_openAddServer()),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  icon: const AppIcon(Symbols.add_rounded, size: 20),
                  label: const Text('添加媒体服务器'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.entry, required this.onTap, required this.onOpenLibrary});

  final _ServerEntry entry;
  final VoidCallback onTap;
  final ValueChanged<MediaLibrary> onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tTokens = maybeTokens(context);
    final colors = storageThemeColors(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: colors.textMuted);
    final productLabel = backendProductLabel(entry.backend);
    final statusColor = entry.isOnline
        ? (tTokens?.good ?? const Color(0xFF4CD495))
        : (tTokens?.danger ?? theme.colorScheme.error);
    final quickLibs = entry.libraries.take(4).toList(growable: false);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outline),
        borderRadius: const BorderRadius.all(Radius.circular(16)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BackendIconBadge(backend: entry.backend, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: V3StatusPill(label: entry.isOnline ? '已连接' : '离线', color: statusColor),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(productLabel, style: muted),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppIcon(Symbols.chevron_right_rounded, size: 22, color: colors.textMuted),
                ],
              ),
              if (quickLibs.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final lib in quickLibs)
                      Material(
                        color: tTokens?.surfaceElevated ?? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.outline, width: 0.8),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => onOpenLibrary(lib),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            child: Text(
                              lib.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tTokens?.text ?? theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pushed page for browsing a specific external media server's libraries on phones.
class PhoneServerLibrariesScreen extends StatefulWidget {
  const PhoneServerLibrariesScreen({
    super.key,
    required this.serverId,
    required this.serverName,
    required this.backend,
    this.initialLibraryGlobalKey,
  });

  final String serverId;
  final String serverName;
  final MediaBackend backend;
  final String? initialLibraryGlobalKey;

  @override
  State<PhoneServerLibrariesScreen> createState() => _PhoneServerLibrariesScreenState();
}

class _PhoneServerLibrariesScreenState extends State<PhoneServerLibrariesScreen> with TickerProviderStateMixin {
  String? _selectedLibraryGlobalKey;
  List<LibraryTabType> _visibleTabs = const [LibraryTabType.browse];
  late TabController _tabController;
  final GlobalKey _browseTabKey = GlobalKey();
  bool _browseFiltersActive = false;

  @override
  void initState() {
    super.initState();
    _selectedLibraryGlobalKey = widget.initialLibraryGlobalKey;
    _tabController = TabController(length: _visibleTabs.length, vsync: this)..addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  void _syncTabsFor(MediaLibrary library) {
    final nextTabs = visibleLibraryTabs(library);
    if (_listEquals(nextTabs, _visibleTabs)) return;
    _visibleTabs = nextTabs;
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _tabController = TabController(length: nextTabs.length, vsync: this)..addListener(_onTabChanged);
  }

  bool _listEquals(List<LibraryTabType> a, List<LibraryTabType> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  String _tabLabel(LibraryTabType type) => switch (type) {
    LibraryTabType.recommended => t.libraries.tabs.recommended,
    LibraryTabType.browse => t.libraries.tabs.browse,
    LibraryTabType.collections => t.libraries.tabs.collections,
    LibraryTabType.genres => t.libraries.tabs.genres,
    LibraryTabType.playlists => t.libraries.tabs.playlists,
  };

  Future<void> _openGenre(MediaLibrary library, LibraryGenre genre, {required bool canGroupByFolders}) async {
    await saveGenreBrowseSelection(library, genre, canGroupByFolders: canGroupByFolders);
    if (!mounted) return;
    final browseIndex = _visibleTabs.indexOf(LibraryTabType.browse);
    if (browseIndex < 0) return;
    final Object? browse = _browseTabKey.currentState;
    if (browse is Refreshable) browse.refresh();
    _tabController.animateTo(browseIndex);
  }

  void _showBrowseOptions() {
    final state = _browseTabKey.currentState;
    if (state == null) return;
    (state as dynamic).showBrowseOptionsSheet();
  }

  @override
  Widget build(BuildContext context) {
    if (OverlaySheetController.maybeOf(context) != null) {
      return _buildScaffold(context);
    }
    return OverlaySheetHost(canPop: true, child: Builder(builder: (sheetCtx) => _buildScaffold(sheetCtx)));
  }

  Widget _buildScaffold(BuildContext context) {
    final librariesProvider = context.watch<LibrariesProvider>();
    final hiddenKeys = context.watch<HiddenLibrariesProvider>().hiddenLibraryKeys;
    final serverLibraries = librariesProvider.libraries
        .where((l) => l.serverId == widget.serverId && !hiddenKeys.contains(l.globalKey))
        .toList(growable: false);

    final selectedLibrary = serverLibraries.isEmpty
        ? null
        : (serverLibraries.where((l) => l.globalKey == _selectedLibraryGlobalKey).firstOrNull ?? serverLibraries.first);

    if (selectedLibrary != null) {
      _selectedLibraryGlobalKey = selectedLibrary.globalKey;
      _syncTabsFor(selectedLibrary);
    }

    final currentTabType = _visibleTabs[_tabController.index.clamp(0, _visibleTabs.length - 1).toInt()];
    final showFilterButton = selectedLibrary != null && currentTabType == LibraryTabType.browse;
    final canGroupByFolders =
        selectedLibrary != null &&
        !selectedLibrary.isShared &&
        (context.select<MultiServerProvider, bool>(
          (p) =>
              serverIdOrNull(selectedLibrary.serverId) != null &&
              (p.getClientForServer(serverIdOrNull(selectedLibrary.serverId)!)?.capabilities.folderGrouping ?? false),
        ));

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BackendBadge(backend: widget.backend, size: 18),
            const SizedBox(width: 8),
            Flexible(child: Text(widget.serverName, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          if (showFilterButton)
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: t.libraries.libraryOptions,
                  icon: const AppIcon(Symbols.tune_rounded),
                  onPressed: _showBrowseOptions,
                ),
                if (_browseFiltersActive)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: IgnorePointer(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, shape: BoxShape.circle),
                      ),
                    ),
                  ),
              ],
            ),
          if (selectedLibrary != null && MediaListPlaybackLauncher.canShuffleLibrary(selectedLibrary))
            IconButton(
              tooltip: t.libraries.shuffleLibrary,
              icon: const AppIcon(Symbols.shuffle_rounded),
              onPressed: () => unawaited(MediaListPlaybackLauncher.shuffleLibrary(context, selectedLibrary)),
            ),
          IconButton(
            tooltip: t.common.refresh,
            icon: const AppIcon(Symbols.refresh_rounded),
            onPressed: () => unawaited(librariesProvider.refresh()),
          ),
        ],
      ),
      body: selectedLibrary == null
          ? (librariesProvider.isLoading
                ? const Center(child: CircularProgressIndicator())
                : EmptyStateWidget(message: t.libraries.noLibrariesFound, icon: Symbols.video_library_rounded))
          : Column(
              children: [
                if (serverLibraries.length > 1)
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      children: [
                        for (var i = 0; i < serverLibraries.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          _ServerChip(
                            label: serverLibraries[i].title,
                            selected: serverLibraries[i].globalKey == selectedLibrary.globalKey,
                            onTap: () {
                              setState(() {
                                _selectedLibraryGlobalKey = serverLibraries[i].globalKey;
                                _browseFiltersActive = false;
                              });
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                if (_visibleTabs.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    child: SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < _visibleTabs.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            _ServerChip(
                              label: _tabLabel(_visibleTabs[i]),
                              selected: _tabController.index == i,
                              onTap: () => _tabController.animateTo(i),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: PrimaryScrollController.none(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: TabBarView(
                        key: ValueKey(selectedLibrary.globalKey),
                        controller: _tabController,
                        children: [
                          for (var i = 0; i < _visibleTabs.length; i++)
                            _buildTabBody(
                              _visibleTabs[i],
                              library: selectedLibrary,
                              canGroupByFolders: canGroupByFolders,
                              isActive: _tabController.index == i,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTabBody(
    LibraryTabType type, {
    required MediaLibrary library,
    required bool canGroupByFolders,
    required bool isActive,
  }) {
    return switch (type) {
      LibraryTabType.recommended => LibraryRecommendedTab(
        library: library,
        isActive: isActive,
        suppressAutoFocus: true,
      ),
      LibraryTabType.browse => LibraryBrowseTab(
        key: _browseTabKey,
        library: library,
        canGroupByFolders: canGroupByFolders,
        isActive: isActive,
        suppressAutoFocus: true,
        onFiltersActiveChanged: (active) {
          if (_browseFiltersActive == active || !mounted) return;
          setState(() => _browseFiltersActive = active);
        },
      ),
      LibraryTabType.collections => LibraryCollectionsTab(
        library: library,
        isActive: isActive,
        suppressAutoFocus: true,
      ),
      LibraryTabType.genres => LibraryGenresTab(
        library: library,
        isActive: isActive,
        suppressAutoFocus: true,
        onGenreSelected: (genre) => unawaited(_openGenre(library, genre, canGroupByFolders: canGroupByFolders)),
      ),
      LibraryTabType.playlists => LibraryPlaylistsTab(library: library, isActive: isActive, suppressAutoFocus: true),
    };
  }
}

class _ServerChip extends StatelessWidget {
  const _ServerChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tTokens = tokens(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.primary : tTokens.surface,
      shape: StadiumBorder(side: BorderSide(color: selected ? scheme.primary : tTokens.outline, width: 0.8)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? scheme.onPrimary : tTokens.text,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
