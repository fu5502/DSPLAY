import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../exceptions/media_server_exceptions.dart';
import '../focus/focus_memory_tracker.dart';
import '../focus/focusable_text_field.dart';
import '../focus/focusable_wrapper.dart';
import '../i18n/strings.g.dart';
import '../media/ids.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_item_merge.dart';
import '../media/media_person.dart';
import '../media/search_hit.dart';
import '../mixins/debounced_media_search.dart';
import '../mixins/mounted_set_state_mixin.dart';
import '../mixins/refreshable.dart';
import '../navigation/main_screen_scope.dart';
import '../providers/hidden_libraries_provider.dart';
import '../providers/libraries_provider.dart';
import '../providers/multi_server_provider.dart';
import '../providers/discover_provider.dart';
import '../services/data_aggregation_service.dart';
import '../services/settings_service.dart';
import '../theme/mono_tokens.dart';
import '../theme/v3_surfaces.dart';
import '../utils/app_logger.dart';
import '../utils/content_utils.dart';
import '../utils/platform_detector.dart';
import '../utils/snackbar_helper.dart';
import '../utils/media_server_http_client.dart';
import '../utils/search_relevance.dart';
import '../widgets/app_icon.dart';
import '../widgets/desktop_app_bar.dart';
import '../widgets/desktop_top_bar.dart';
import '../widgets/loading_indicator_box.dart';
import '../widgets/search_input_field.dart';
import '../widgets/focusable_media_card.dart';
import '../widgets/media_card.dart';
import '../widgets/focusable_tab_chip.dart';
import '../widgets/person_search_row.dart';
import '../widgets/sliver_cross_axis_layout_builder.dart';
import '../widgets/system_bottom_inset.dart';
import '../utils/focus_utils.dart';
import 'libraries/state_messages.dart';
import 'main_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.autofocus = true, this.initialQuery});

  /// Whether the search field should take focus as soon as the screen opens.
  ///
  /// Pushed from the phone library's search box this is true so the keyboard
  /// comes up; a query delivered by the companion remote passes false so the
  /// on-screen keyboard never opens.
  final bool autofocus;

  /// A query to run as soon as the screen opens (companion remote search).
  final String? initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with
        Refreshable,
        ManualRefreshable,
        FullRefreshable,
        SearchInputFocusable,
        FocusableTab,
        MountedSetStateMixin,
        DebouncedMediaSearch<SearchScreen, SearchHit> {
  String? _focusResultsForQuery;
  final _tvTextInputController = TvTextInputController();
  AbortController? _activeSearchAbort;
  ({String query, SearchAggregationResult result})? _pendingSearchOutcome;

  /// Filter over the current results: everything, one media kind, or only
  /// people. Chips and the filtered views derive from [_searchCandidates] and
  /// [_searchPeople] — the pre-rank pools behind the ranked [searchResults] —
  /// so a kind ranked out of the "All" top-N still gets a chip, and selecting
  /// a chip shows everything the servers returned for it.
  _SearchFilter _selectedFilter = const _AllResults();
  List<MediaItem> _searchCandidates = const [];
  List<MediaPerson> _searchPeople = const [];
  List<MediaKind> _candidateKinds = const [];
  List<SearchHit>? _filteredResults;
  late final FocusNode _allChipFocusNode = FocusNode(debugLabel: 'SearchKindChipAll');
  late final FocusNode _peopleChipFocusNode = FocusNode(debugLabel: 'SearchPeopleChip');
  final Map<MediaKind, FocusNode> _kindChipFocusNodes = {};
  late final FocusMemoryTracker _tvIdleFocusTracker = FocusMemoryTracker(debugLabelPrefix: 'tv_search_idle');
  late final FocusNode _tvRightFirstFocusNode = FocusNode(debugLabel: 'tv_search_right_first');

  static const _tvHotWords = ['4K', '杜比视界', '科幻', '悬疑', '纪录片'];
  static const _recentSearchesKey = 'dsplay_recent_search_queries';
  static const _maxRecentSearches = 8;
  List<String> _recentSearches = const [];
  static const _tvKeyboardKeys = [
    'A', 'B', 'C', 'D', 'E', 'F',
    'G', 'H', 'I', 'J', 'K', 'L',
    'M', 'N', 'O', 'P', 'Q', 'R',
    'S', 'T', 'U', 'V', 'W', 'X',
    'Y', 'Z', '0', '1', '2', '3',
    '4', '5', '6', '7', '8', '9',
  ];

  HiddenLibrariesProvider? _hiddenLibraries;
  Set<String> _lastSeenHiddenKeys = const {};

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) FocusUtils.requestFocusAfterBuild(this, searchFocusNode);
    final initialQuery = widget.initialQuery?.trim();
    if (initialQuery != null && initialQuery.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) submitSearchQuery(initialQuery);
      });
    }
    unawaited(_bindHiddenLibraries());
    unawaited(_loadRecentSearches());
  }

  Future<void> _loadRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_recentSearchesKey) ?? const <String>[];
      if (!mounted) return;
      setState(() => _recentSearches = saved.where((e) => e.trim().isNotEmpty).take(_maxRecentSearches).toList());
    } catch (_) {
      /* Safe no-op in minimal test environments without SharedPreferences */
    }
  }

  void _recordRecentSearch(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final next = [trimmed, ..._recentSearches.where((e) => e != trimmed)].take(_maxRecentSearches).toList();
    setState(() => _recentSearches = next);
    unawaited(_persistRecentSearches(next));
  }

  void _clearRecentSearches() {
    if (_recentSearches.isEmpty) return;
    setState(() => _recentSearches = const []);
    unawaited(_persistRecentSearches(const []));
  }

  Future<void> _persistRecentSearches(List<String> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentSearchesKey, items);
    } catch (_) {
      /* Ignore storage failure */
    }
  }

  void _applyRecentSearch(String query) {
    _recordRecentSearch(query);
    searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    unawaited(runSearch(query));
  }

  Widget _buildRecentSearchesBlock(BuildContext context, {double maxWidth = 420}) {
    if (_recentSearches.isEmpty) return const SizedBox.shrink();
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;
    return ConstrainedBox(
      key: const Key('search_recent_queries'),
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(Symbols.history_rounded, size: 15, color: th?.textMuted ?? scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                '最近搜索',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: th?.textMuted ?? scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _clearRecentSearches,
                child: Text(
                  '清空',
                  style: theme.textTheme.labelSmall?.copyWith(color: th?.textMuted ?? scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in _recentSearches)
                Material(
                  color: th?.surface ?? scheme.surface,
                  shape: StadiumBorder(side: BorderSide(color: th?.outline ?? scheme.outlineVariant)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _applyRecentSearch(q),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon(Symbols.search_rounded, size: 13, color: accent),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              q,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _hiddenLibraries?.removeListener(_onHiddenLibrariesChanged);
    _allChipFocusNode.dispose();
    _peopleChipFocusNode.dispose();
    for (final node in _kindChipFocusNodes.values) {
      node.dispose();
    }
    _tvRightFirstFocusNode.dispose();
    _tvIdleFocusTracker.dispose();
    super.dispose();
  }

  /// Re-run the visible query when a library is hidden or unhidden while
  /// results are on screen. The listener is attached only after the provider
  /// has hydrated, so its initial load notification cannot race the first
  /// query — which awaits that same hydration — into running twice.
  Future<void> _bindHiddenLibraries() async {
    final hiddenLibraries = context.read<HiddenLibrariesProvider>();
    await hiddenLibraries.ensureInitialized();
    if (!mounted) return;
    _lastSeenHiddenKeys = Set.of(hiddenLibraries.hiddenLibraryKeys);
    _hiddenLibraries = hiddenLibraries..addListener(_onHiddenLibrariesChanged);
  }

  void _onHiddenLibrariesChanged() {
    final hiddenLibraries = _hiddenLibraries;
    if (hiddenLibraries == null || !mounted) return;
    final currentKeys = hiddenLibraries.hiddenLibraryKeys;
    if (currentKeys.length == _lastSeenHiddenKeys.length && currentKeys.containsAll(_lastSeenHiddenKeys)) {
      return;
    }
    _lastSeenHiddenKeys = Set.of(currentKeys);
    final query = searchController.text.trim();
    if (query.isEmpty || !hasSearched) return;
    unawaited(runSearch(query));
  }

  @override
  String get searchDebugLabel => 'Search';

  @override
  Future<List<SearchHit>> performSearchQuery(String query) async {
    final multiServerProvider = Provider.of<MultiServerProvider>(context, listen: false);
    if (!multiServerProvider.hasConnectedServers) {
      throw const _SearchUnavailableException();
    }

    // Hidden-library keys must be hydrated before the first query, or a cold
    // start would filter nothing. Read before any await: the profile subtree
    // can be torn down mid-search.
    final hiddenLibraries = context.read<HiddenLibrariesProvider>();
    await hiddenLibraries.ensureInitialized();
    if (!mounted) return const [];

    final abort = AbortController();
    _activeSearchAbort = abort;
    try {
      final result = await multiServerProvider.aggregationService.searchAcrossServers(
        query,
        hiddenLibraryKeys: hiddenLibraries.hiddenLibraryKeys,
        abort: abort,
      );
      abort.throwIfAborted();
      if (result.succeededServerIds.isEmpty && result.failedServerIds.isNotEmpty) {
        throw const _SearchUnavailableException();
      }
      if (result.succeededServerIds.isEmpty && result.cancelledServerIds.isNotEmpty) {
        throw MediaServerHttpException(
          type: MediaServerHttpErrorType.cancelled,
          message: 'Search was cancelled before any server completed',
        );
      }
      _pendingSearchOutcome = (query: query, result: result);
      return result.hits;
    } finally {
      if (identical(_activeSearchAbort, abort)) _activeSearchAbort = null;
    }
  }

  @override
  void onSearchInvalidated() {
    _activeSearchAbort?.abort();
    _activeSearchAbort = null;
    _pendingSearchOutcome = null;
  }

  @override
  void onSearchError(Object error) {
    _focusResultsForQuery = null;
    _pendingSearchOutcome = null;
    _resetFilter();
    final message = error is _SearchUnavailableException
        ? t.errors.searchUnavailable
        : t.errors.searchFailed(error: error);
    showErrorSnackBar(context, message);
  }

  @override
  void onSearchCleared() {
    _focusResultsForQuery = null;
    _pendingSearchOutcome = null;
    _resetFilter();
  }

  @override
  void onSearchCompleted(String query, List<SearchHit> results) {
    final outcome = _pendingSearchOutcome;
    _pendingSearchOutcome = null;
    final matched = outcome != null && outcome.query == query ? outcome.result : null;

    // Committed alongside the results the pending setState renders (build has
    // not run yet): the pre-rank pools the filter chips derive from. A selected
    // filter survives a refined query as long as it still has candidates;
    // otherwise it falls back to "All".
    _searchCandidates =
        matched?.candidates ??
        [
          for (final hit in results)
            if (hit case MediaSearchHit(:final item)) item,
        ];
    _searchPeople =
        matched?.people ??
        [
          for (final hit in results)
            if (hit case PersonSearchHit(:final person)) person,
        ];
    _candidateKinds = _kindsIn(_searchCandidates);
    if (!_hasCandidatesFor(_selectedFilter)) _selectedFilter = const _AllResults();
    _filteredResults = _rankFilteredResults(_selectedFilter, query);

    if (matched != null && matched.failedServerIds.isNotEmpty) {
      showAppSnackBar(context, t.messages.searchPartialResults);
    }

    if (_focusResultsForQuery == null || _focusResultsForQuery != query) return;
    _focusResultsForQuery = null;
    if (results.isEmpty) return;
    if (searchController.text.trim() != query) return; // user kept editing
    FocusUtils.requestFocusAfterBuild(this, firstResultFocusNode);
  }

  /// OSK "Search" / hardware Enter on TV additionally focuses the results
  /// when the forced search lands.
  @override
  void handleSearchSubmit() {
    final query = searchController.text.trim();
    if (query.isEmpty) return;
    if (searchResults.isEmpty || isSearching || query != lastSearchedQuery) {
      _focusResultsForQuery = query;
    }
    super.handleSearchSubmit();
  }

  @override
  void refresh() {
    if (!mounted) return;
    runSearch(searchController.text.trim());
  }

  /// Cmd+R / Ctrl+R re-runs the query currently on screen; `runSearch` no-ops
  /// on an empty field.
  @override
  void manualRefresh() => refresh();

  /// Focus the search input field
  @override
  void focusSearchInput() {
    if (!mounted) return;
    searchFocusNode.requestFocus();
  }

  @override
  void focusActiveTabIfReady() {
    if (!mounted) return;
    searchFocusNode.requestFocus();
  }

  /// Apply a complete query submitted from the Plezy companion remote: set the
  /// text, dismiss any open on-screen keyboard, land focus on the input without
  /// (re)opening the OSK, and run the search now — the first result takes focus
  /// when it lands (via onSearchCompleted). The user already typed the query on
  /// their phone, so the TV keyboard must never be up afterwards.
  @override
  void submitSearchQuery(String query) {
    if (!mounted) return;
    final trimmed = query.trim();
    searchController.text = trimmed; // listener arms the debounce / resets state

    // Focusing the field normally auto-opens the OSK; a remote search must not
    // show it, and must dismiss one the TV user already had open (the phone's
    // Search chip sends tabSearch before the query arrives).
    _tvTextInputController.closeTextInput();
    if (trimmed.isEmpty) return;

    // Land focus on the (visible) input immediately so the D-pad remote is
    // never stranded on the hidden previous tab — while the search is in
    // flight, when it fails, and when it returns nothing. Skipped on phones:
    // there focusing the editable field raises the soft keyboard the remote
    // path must avoid (results take focus instead).
    if (!PlatformDetector.isPhone(context)) _tvTextInputController.focusInputWithoutOpening();

    // Same path as the OSK Search key: jumps straight to already-matching
    // results, or cancels the debounce and runs now; the screen override arms
    // _focusResultsForQuery so results take focus when they land.
    handleSearchSubmit();
  }

  // Public method to fully reload all content (for profile switches)
  @override
  void fullRefresh() {
    if (!mounted) return;
    appLogger.d('SearchScreen.fullRefresh() called - clearing search and reloading');
    // Clearing the field resets the search state through the text listener.
    _focusResultsForQuery = null;
    searchController.clear();
  }

  Future<void> updateItem(MediaItem source) async {
    if (!mounted) return;
    final serverId = source.serverId;
    if (serverId == null) return;

    try {
      final multiServer = context.read<MultiServerProvider>();
      final updated = await multiServer.getClientForServer(ServerId(serverId))?.fetchItem(source.id);
      if (!mounted || updated == null) return;
      // A fresh Jellyfin `fetchItem` carries no library field, and a
      // library-less row would lose its label (#1970); keep the identity
      // and library context the search stamped on the original row.
      final merged = mergeFetchedMediaItem(fetched: updated, fallbackServerId: ServerId(serverId), existing: source);
      // The same row can sit in the ranked "All" list, the filtered view,
      // and the candidate pool; refresh every copy so a later chip switch
      // cannot resurrect the stale row.
      var replaced = _replaceHitByGlobalKey(searchResults, source.globalKey, merged);
      replaced = _replaceByGlobalKey(_searchCandidates, source.globalKey, merged) || replaced;
      final filtered = _filteredResults;
      if (filtered != null) {
        replaced = _replaceHitByGlobalKey(filtered, source.globalKey, merged) || replaced;
      }
      if (replaced) setState(() {});
    } catch (e) {
      appLogger.d('Search item refresh skipped for ${source.globalKey}', error: e);
    }
  }

  void _navigateToSidebar() {
    // Pushed as a phone route, "back" must leave the page (a hardware Back
    // would otherwise be swallowed with nothing to focus behind it).
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    MainScreenFocusScope.focusSidebarOf(context);
  }

  /// Chip display order. `folder`/`unknown` are never search kinds, and
  /// `clip`/`photo` rows (Plex extras, Jellyfin/Emby home and music videos)
  /// stay reachable under "All" without a chip of their own.
  static const List<MediaKind> _kindFilterOrder = [
    MediaKind.movie,
    MediaKind.show,
    MediaKind.season,
    MediaKind.episode,
    MediaKind.artist,
    MediaKind.album,
    MediaKind.track,
    MediaKind.collection,
    MediaKind.playlist,
  ];

  static List<MediaKind> _kindsIn(List<MediaItem> candidates) {
    if (candidates.isEmpty) return const [];
    final present = {for (final item in candidates) item.kind};
    return [
      for (final kind in _kindFilterOrder)
        if (present.contains(kind)) kind,
    ];
  }

  static bool _replaceByGlobalKey(List<MediaItem> items, String globalKey, MediaItem replacement) {
    final index = items.indexWhere((item) => item.globalKey == globalKey);
    if (index == -1) return false;
    items[index] = replacement;
    return true;
  }

  static bool _replaceHitByGlobalKey(List<SearchHit> hits, String globalKey, MediaItem replacement) {
    final index = hits.indexWhere((hit) => hit is MediaSearchHit && hit.globalKey == globalKey);
    if (index == -1) return false;
    hits[index] = MediaSearchHit(replacement);
    return true;
  }

  /// The list the results sliver renders: the aggregation's ranked list, or
  /// the selected filter's pool re-ranked with the full display budget.
  List<SearchHit> get _visibleResults => _filteredResults ?? searchResults;

  /// Chip order: All, the media kinds present, then People.
  List<_SearchFilter> get _filterOptions => [
    const _AllResults(),
    for (final kind in _candidateKinds) _KindResults(kind),
    if (_searchPeople.isNotEmpty) const _PeopleResults(),
  ];

  /// "All" plus a single other option (one kind, or only people) has nothing
  /// to filter.
  bool get _showFilterChips => _candidateKinds.length + (_searchPeople.isEmpty ? 0 : 1) > 1;

  bool _hasCandidatesFor(_SearchFilter filter) => switch (filter) {
    _AllResults() => true,
    _KindResults(:final kind) => _candidateKinds.contains(kind),
    _PeopleResults() => _searchPeople.isNotEmpty,
  };

  /// The selected filter's pool re-ranked with the full display budget, or
  /// null for "All" (the aggregation's ranked list).
  List<SearchHit>? _rankFilteredResults(_SearchFilter filter, String query) {
    switch (filter) {
      case _AllResults():
        return null;
      case _KindResults(:final kind):
        final ofKind = [
          for (final candidate in _searchCandidates)
            if (candidate.kind == kind) candidate,
        ];
        return [
          for (final item in rankMediaSearchResults(ofKind, query, limit: defaultMediaSearchLimit))
            MediaSearchHit(item),
        ];
      case _PeopleResults():
        return [
          for (final person in rankPeopleSearchResults(_searchPeople, query, limit: defaultMediaSearchLimit))
            PersonSearchHit(person),
        ];
    }
  }

  void _selectFilter(_SearchFilter filter) {
    if (filter == _selectedFilter) return;
    setState(() {
      _selectedFilter = filter;
      _filteredResults = _rankFilteredResults(filter, lastSearchedQuery);
    });
  }

  void _resetFilter() {
    _selectedFilter = const _AllResults();
    _searchCandidates = const [];
    _searchPeople = const [];
    _candidateKinds = const [];
    _filteredResults = null;
  }

  FocusNode _chipFocusNode(_SearchFilter filter) => switch (filter) {
    _AllResults() => _allChipFocusNode,
    _KindResults(:final kind) => _kindChipFocusNodes.putIfAbsent(
      kind,
      () => FocusNode(debugLabel: 'SearchKindChip_${kind.id}'),
    ),
    _PeopleResults() => _peopleChipFocusNode,
  };

  /// D-pad landing point for the chip row: the chip that is currently active.
  void _focusFilterChips() => _chipFocusNode(_selectedFilter).requestFocus();

  void _focusFirstResult() {
    if (_visibleResults.isNotEmpty) firstResultFocusNode.requestFocus();
  }

  String _filterLabel(_SearchFilter filter) => switch (filter) {
    _AllResults() => t.libraries.groupings.all,
    _KindResults(:final kind) => _kindFilterLabel(kind),
    _PeopleResults() => t.search.people,
  };

  String _kindFilterLabel(MediaKind kind) => switch (kind) {
    MediaKind.movie => t.libraries.groupings.movies,
    MediaKind.show => t.libraries.groupings.shows,
    MediaKind.season => t.libraries.groupings.seasons,
    MediaKind.episode => t.libraries.groupings.episodes,
    MediaKind.artist => t.libraries.groupings.artists,
    MediaKind.album => t.libraries.groupings.albums,
    MediaKind.track => t.libraries.groupings.tracks,
    MediaKind.collection => t.libraries.tabs.collections,
    MediaKind.playlist => t.libraries.tabs.playlists,
    // Unreachable: excluded from _kindFilterOrder.
    MediaKind.clip || MediaKind.photo || MediaKind.folder || MediaKind.unknown => kind.id,
  };

  void _focusTvKeyboardEntry() {
    if (_tvIdleFocusTracker.restoreFocus(fallbackKey: 'tv_kbd_0')) {
      return;
    }
    searchFocusNode.requestFocus();
  }

  void _focusTvRightPane() {
    if (!isSearching && searchResults.isNotEmpty && _visibleResults.isNotEmpty) {
      if (_showFilterChips) {
        _focusFilterChips();
      } else {
        firstResultFocusNode.requestFocus();
      }
      return;
    }
    if (_tvRightFirstFocusNode.canRequestFocus) {
      _tvRightFirstFocusNode.requestFocus();
    }
  }

  void _appendTvSearchText(String text) {
    _tvTextInputController.closeTextInput();
    final next = '${searchController.text}$text';
    searchController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _backspaceTvSearchText() {
    _tvTextInputController.closeTextInput();
    final current = searchController.text;
    if (current.isEmpty) return;
    final runes = current.runes.toList();
    runes.removeLast();
    final next = String.fromCharCodes(runes);
    searchController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _clearTvSearchText() {
    _tvTextInputController.closeTextInput();
    searchController.clear();
    setState(_resetFilter);
  }

  void _submitTvHotWord(String word) {
    _tvTextInputController.closeTextInput();
    searchController.value = TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
    );
    handleSearchSubmit();
  }

  Widget _buildFilterChips({VoidCallback? onNavigateLeftFirst}) {
    // Chips trap RIGHT to keep focus inside the strip (see
    // FocusableChipStateMixin), so left/right neighbors are wired explicitly,
    // like every other tab-chip strip.
    final filters = _filterOptions;
    return SliverToBoxAdapter(
      child: Padding(
        // The search field's own bottom padding provides the gap above; the
        // results sliver below shrinks its top padding to match (16/16 visual
        // rhythm around the strip instead of the default 24/24).
        padding: EdgeInsets.symmetric(horizontal: onNavigateLeftFirst != null ? 24 : 16),
        child: TabChipStrip(
          children: [
            for (final (index, filter) in filters.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              FocusableTabChip(
                label: _filterLabel(filter),
                isSelected: _selectedFilter == filter,
                focusNode: _chipFocusNode(filter),
                onSelect: () => _selectFilter(filter),
                onNavigateLeft: index == 0
                    ? (onNavigateLeftFirst ?? _navigateToSidebar)
                    : () => _chipFocusNode(filters[index - 1]).requestFocus(),
                onNavigateRight: index < filters.length - 1
                    ? () => _chipFocusNode(filters[index + 1]).requestFocus()
                    : null,
                onNavigateUp: focusSearchInput,
                onNavigateDown: _focusFirstResult,
                onBack: onNavigateLeftFirst ?? _navigateToSidebar,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultsList(BuildContext context) {
    final multiServer = context.watch<MultiServerProvider>();
    final libraries = context.watch<LibrariesProvider>();
    final showServerName = multiServer.totalServerCount > 1;
    final showChips = _showFilterChips;
    final visible = _visibleResults;
    final isDesktopNonTv = PlatformDetector.isDesktopNonTv(context);
    final isTv = PlatformDetector.isTV();

    Widget buildHitTile(int index, {bool twoColumn = false}) {
      final isFirst = index == 0;
      final onNavigateUp = isFirst ? (showChips ? _focusFilterChips : focusSearchInput) : null;
      final navLeft = (twoColumn && index.isOdd) ? null : _navigateToSidebar;
      return switch (visible[index]) {
        MediaSearchHit(:final item) => FocusableMediaCard(
          key: Key(item.globalKey),
          item: item,
          viewModeOverride: ViewMode.list,
          disableScale: true,
          focusNode: isFirst ? firstResultFocusNode : null,
          onRefresh: updateItem,
          onListRefresh: refresh,
          onNavigateLeft: navLeft,
          onNavigateUp: onNavigateUp,
          showServerName: showServerName,
          libraryName: libraries.libraryLabelFor(item),
        ),
        PersonSearchHit(:final person) => PersonSearchRow(
          key: Key(person.globalKey),
          person: person,
          focusNode: isFirst ? firstResultFocusNode : null,
          showServerName: showServerName,
          onNavigateLeft: navLeft,
          onNavigateUp: onNavigateUp,
        ),
      };
    }

    if (isDesktopNonTv || isTv) {
      final minGridExtent = isTv ? 860.0 : 640.0;
      return SliverPadding(
        padding: showChips
            ? EdgeInsets.fromLTRB(isTv ? 20 : 24, 8, isTv ? 20 : 24, 24)
            : EdgeInsets.all(isTv ? 20 : 24),
        sliver: SliverCrossAxisLayoutBuilder(
          builder: (context, crossAxisExtent) {
            if (crossAxisExtent < minGridExtent) {
              return SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => buildHitTile(index),
                  childCount: visible.length,
                  addAutomaticKeepAlives: false,
                  addSemanticIndexes: false,
                ),
              );
            }
            return SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: isTv ? 12 : 10,
                crossAxisSpacing: isTv ? 14 : 10,
                mainAxisExtent: isTv ? 126 : 122,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => buildHitTile(index, twoColumn: true),
                childCount: visible.length,
                addAutomaticKeepAlives: false,
                addSemanticIndexes: false,
              ),
            );
          },
        ),
      );
    }

    return buildResultsSliver(
      childCount: visible.length,
      // Half the default top padding when the chip strip sits directly above:
      // the strip already separates results from the search field.
      padding: showChips ? const EdgeInsets.fromLTRB(16, 8, 16, 16) : const EdgeInsets.all(16),
      (context, index) => buildHitTile(index),
    );
  }

  Widget _buildTvIdleContent(BuildContext context) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;
    const hotWords = ['4K', '杜比视界', '科幻', '悬疑', '纪录片'];

    LibrariesProvider? librariesProvider;
    try {
      librariesProvider = context.watch<LibrariesProvider?>();
    } on ProviderNotFoundException {
      librariesProvider = null;
    }
    HiddenLibrariesProvider? hiddenProvider;
    try {
      hiddenProvider = context.watch<HiddenLibrariesProvider?>();
    } on ProviderNotFoundException {
      hiddenProvider = null;
    }
    final hiddenKeys = hiddenProvider?.hiddenLibraryKeys ?? const <String>{};
    final visibleLibs = (librariesProvider?.libraries ?? const [])
        .where((l) => !hiddenKeys.contains(l.globalKey))
        .toList(growable: false);

    return SliverLayoutBuilder(
      builder: (context, sliverConstraints) {
        final contentWidth = (sliverConstraints.crossAxisExtent - 48).clamp(240.0, 920.0);
        const gap = 12.0;
        final cols = contentWidth >= 760 ? 3 : 2;
        final cardWidth = ((contentWidth - gap * (cols - 1)) / cols).clamp(160.0, 320.0);

        return SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '遥控快捷热词 · 点击立即搜索',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: th?.textMuted ?? scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < hotWords.length; i++)
                          FocusableTabChip(
                            label: hotWords[i],
                            isSelected: false,
                            focusNode: _tvIdleFocusTracker.get('hot_$i'),
                            onSelect: () {
                              searchController.text = hotWords[i];
                              searchController.selection = TextSelection.collapsed(offset: hotWords[i].length);
                              _tvTextInputController.closeTextInput();
                              handleSearchSubmit();
                            },
                            onNavigateLeft: i == 0
                                ? _navigateToSidebar
                                : () => _tvIdleFocusTracker.get('hot_${i - 1}').requestFocus(),
                            onNavigateRight: i < hotWords.length - 1
                                ? () => _tvIdleFocusTracker.get('hot_${i + 1}').requestFocus()
                                : null,
                            onNavigateUp: focusSearchInput,
                            onNavigateDown: visibleLibs.isNotEmpty
                                ? () => _tvIdleFocusTracker.get('lib_${visibleLibs.first.globalKey}').requestFocus()
                                : null,
                            onBack: _navigateToSidebar,
                          ),
                      ],
                    ),
                    if (visibleLibs.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Text(
                        '按媒体库直达',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: th?.textMuted ?? scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (var i = 0; i < visibleLibs.length; i++)
                            Builder(
                              builder: (context) {
                                final lib = visibleLibs[i];
                                final col = i % cols;
                                final row = i ~/ cols;
                                return SizedBox(
                                  width: cardWidth,
                                  child: FocusableWrapper(
                                    focusNode: _tvIdleFocusTracker.get('lib_${lib.globalKey}'),
                                    borderRadius: 14,
                                    disableScale: true,
                                    descendantsAreFocusable: false,
                                    onSelect: () => MainScreenFocusScope.of(
                                      context,
                                      listen: false,
                                    )?.selectLibrary?.call(lib.globalKey),
                                    onNavigateLeft: col == 0
                                        ? _navigateToSidebar
                                        : () => _tvIdleFocusTracker
                                            .get('lib_${visibleLibs[i - 1].globalKey}')
                                            .requestFocus(),
                                    onNavigateRight: col < cols - 1 && i + 1 < visibleLibs.length
                                        ? () => _tvIdleFocusTracker
                                            .get('lib_${visibleLibs[i + 1].globalKey}')
                                            .requestFocus()
                                        : null,
                                    onNavigateUp: row == 0
                                        ? () => _tvIdleFocusTracker.get('hot_0').requestFocus()
                                        : () => _tvIdleFocusTracker
                                            .get('lib_${visibleLibs[i - cols].globalKey}')
                                            .requestFocus(),
                                    onNavigateDown: i + cols < visibleLibs.length
                                        ? () => _tvIdleFocusTracker
                                            .get('lib_${visibleLibs[i + cols].globalKey}')
                                            .requestFocus()
                                        : null,
                                    onBack: _navigateToSidebar,
                                    child: InkWell(
                                      canRequestFocus: false,
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () => MainScreenFocusScope.of(
                                        context,
                                        listen: false,
                                      )?.selectLibrary?.call(lib.globalKey),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                        decoration: BoxDecoration(
                                          color: th?.surface ?? scheme.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: th?.outline ?? scheme.outlineVariant),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 36,
                                              height: 36,
                                              decoration: BoxDecoration(
                                                color: th?.accentSoft ?? accent.withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: AppIcon(
                                                ContentTypeHelper.getLibraryIcon(lib.kind.id),
                                                size: 19,
                                                fill: 1,
                                                color: accent,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                lib.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.titleSmall?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            AppIcon(
                                              Symbols.chevron_right_rounded,
                                              size: 18,
                                              color: th?.textMuted ?? scheme.onSurfaceVariant,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 20),
                      Text(
                        t.search.enterTitleActorOrKeyword,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: th?.textMuted ?? scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTvKeyboardPane(BuildContext context, {required Widget searchField, required double width}) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;
    final activeQuery = searchController.text.trim();
    final compact = width < 320;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: th?.surface ?? scheme.surface,
        border: Border(right: BorderSide(color: th?.outline ?? scheme.outlineVariant)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    t.common.search,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Text(
                    '遥控器拼写',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: th?.textMuted ?? scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            searchField,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '快捷热词',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: th?.textMuted ?? scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < _tvHotWords.length; i++)
                        _TvSearchKeyButton(
                          label: _tvHotWords[i],
                          focusNode: _tvIdleFocusTracker.get('hot_$i'),
                          selected: activeQuery == _tvHotWords[i],
                          height: 32,
                          horizontalPadding: 11,
                          fontSize: 12.5,
                          borderRadius: 999,
                          onSelect: () => _submitTvHotWord(_tvHotWords[i]),
                          onNavigateLeft: i == 0
                              ? _navigateToSidebar
                              : () => _tvIdleFocusTracker.get('hot_${i - 1}').requestFocus(),
                          onNavigateRight: i < _tvHotWords.length - 1
                              ? () => _tvIdleFocusTracker.get('hot_${i + 1}').requestFocus()
                              : _focusTvRightPane,
                          onNavigateUp: focusSearchInput,
                          onNavigateDown: () => _tvIdleFocusTracker.get('tv_kbd_0').requestFocus(),
                          onBack: _navigateToSidebar,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '拼音首字母 / 字母数字（即输即搜）',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: th?.textMuted ?? scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, kbdConstraints) {
                      const cols = 6;
                      const spacing = 6.0;
                      final keyWidth = ((kbdConstraints.maxWidth - spacing * (cols - 1)) / cols).clamp(32.0, 64.0);
                      final keyHeight = compact ? 34.0 : 38.0;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (var i = 0; i < _tvKeyboardKeys.length; i++)
                            Builder(
                              builder: (_) {
                                final row = i ~/ cols;
                                final col = i % cols;
                                final ch = _tvKeyboardKeys[i];
                                return SizedBox(
                                  width: keyWidth,
                                  child: _TvSearchKeyButton(
                                    label: ch,
                                    focusNode: _tvIdleFocusTracker.get('tv_kbd_$i'),
                                    height: keyHeight,
                                    horizontalPadding: 0,
                                    fontSize: compact ? 13 : 14.5,
                                    borderRadius: 9,
                                    centered: true,
                                    onSelect: () => _appendTvSearchText(ch),
                                    onNavigateLeft: col == 0
                                        ? _navigateToSidebar
                                        : () => _tvIdleFocusTracker.get('tv_kbd_${i - 1}').requestFocus(),
                                    onNavigateRight: col == cols - 1
                                        ? _focusTvRightPane
                                        : () => _tvIdleFocusTracker.get('tv_kbd_${i + 1}').requestFocus(),
                                    onNavigateUp: row == 0
                                        ? () => _tvIdleFocusTracker.get('hot_0').requestFocus()
                                        : () => _tvIdleFocusTracker.get('tv_kbd_${i - cols}').requestFocus(),
                                    onNavigateDown: row == 5
                                        ? () => _tvIdleFocusTracker
                                              .get(col < 2 ? 'tv_kbd_space' : (col < 4 ? 'tv_kbd_back' : 'tv_kbd_clear'))
                                              .requestFocus()
                                        : () => _tvIdleFocusTracker.get('tv_kbd_${i + cols}').requestFocus(),
                                    onBack: _navigateToSidebar,
                                  ),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _TvSearchKeyButton(
                          label: '空格',
                          focusNode: _tvIdleFocusTracker.get('tv_kbd_space'),
                          height: 36,
                          fontSize: 13,
                          borderRadius: 10,
                          centered: true,
                          onSelect: () => _appendTvSearchText(' '),
                          onNavigateLeft: _navigateToSidebar,
                          onNavigateRight: () => _tvIdleFocusTracker.get('tv_kbd_back').requestFocus(),
                          onNavigateUp: () => _tvIdleFocusTracker.get('tv_kbd_30').requestFocus(),
                          onBack: _navigateToSidebar,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _TvSearchKeyButton(
                          label: '退格',
                          focusNode: _tvIdleFocusTracker.get('tv_kbd_back'),
                          height: 36,
                          fontSize: 13,
                          borderRadius: 10,
                          centered: true,
                          onSelect: _backspaceTvSearchText,
                          onNavigateLeft: () => _tvIdleFocusTracker.get('tv_kbd_space').requestFocus(),
                          onNavigateRight: () => _tvIdleFocusTracker.get('tv_kbd_clear').requestFocus(),
                          onNavigateUp: () => _tvIdleFocusTracker.get('tv_kbd_32').requestFocus(),
                          onBack: _navigateToSidebar,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _TvSearchKeyButton(
                          label: '清空',
                          focusNode: _tvIdleFocusTracker.get('tv_kbd_clear'),
                          height: 36,
                          fontSize: 13,
                          borderRadius: 10,
                          centered: true,
                          accentText: activeQuery.isNotEmpty ? accent : null,
                          onSelect: _clearTvSearchText,
                          onNavigateLeft: () => _tvIdleFocusTracker.get('tv_kbd_back').requestFocus(),
                          onNavigateRight: _focusTvRightPane,
                          onNavigateUp: () => _tvIdleFocusTracker.get('tv_kbd_35').requestFocus(),
                          onBack: _navigateToSidebar,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTvRightPane(BuildContext context) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;

    if (isSearching) {
      return CustomScrollView(primary: false, slivers: [LoadingIndicatorBox.sliver]);
    }
    if (!hasSearched) {
      return CustomScrollView(
        primary: false,
        slivers: [..._buildTvSplitIdleSlivers(context)],
      );
    }
    if (lastSearchFailed) {
      return CustomScrollView(
        primary: false,
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: StateMessageWidget(message: t.explore.searchFailed, icon: Symbols.error_rounded, iconSize: 72),
          ),
        ],
      );
    }
    if (searchResults.isEmpty) {
      return CustomScrollView(
        primary: false,
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: StateMessageWidget(
              message: t.messages.noResultsFound,
              subtitle: t.search.tryDifferentTerm,
              icon: Symbols.search_off_rounded,
              iconSize: 72,
            ),
          ),
        ],
      );
    }

    return CustomScrollView(
      primary: false,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '「${searchController.text.trim()}」匹配结果',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 10),
                V3StatusPill(
                  label: _selectedFilter is _AllResults
                      ? '共 ${_visibleResults.length} 条结果'
                      : '共 ${_visibleResults.length} 条 · ${_filterLabel(_selectedFilter)}',
                  color: _selectedFilter is _AllResults
                      ? (th?.textMuted ?? scheme.onSurfaceVariant)
                      : accent,
                  backgroundColor: _selectedFilter is _AllResults
                      ? (th?.surfaceElevated ?? scheme.surfaceContainerHigh)
                      : (th?.accentSoft ?? accent.withValues(alpha: 0.14)),
                  borderColor: _selectedFilter is _AllResults
                      ? (th?.outline ?? scheme.outlineVariant)
                      : (th?.accentBorder ?? accent),
                  showDot: false,
                ),
              ],
            ),
          ),
        ),
        if (_showFilterChips) _buildFilterChips(onNavigateLeftFirst: _focusTvKeyboardEntry),
        ..._buildTvSplitResultsSlivers(context),
      ],
    );
  }

  List<Widget> _buildTvSplitIdleSlivers(BuildContext context) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;

    HiddenLibrariesProvider? hiddenProvider;
    try {
      hiddenProvider = context.watch<HiddenLibrariesProvider?>();
    } on ProviderNotFoundException {
      hiddenProvider = null;
    }
    final hiddenKeys = hiddenProvider?.hiddenLibraryKeys ?? const <String>{};

    DiscoverProvider? discoverProvider;
    try {
      discoverProvider = context.watch<DiscoverProvider?>();
    } on ProviderNotFoundException {
      discoverProvider = null;
    }

    final seenKeys = <String>{};
    final recommendations = <MediaItem>[];
    if (discoverProvider != null) {
      for (final item in discoverProvider.onDeck) {
        if (hiddenKeys.contains(item.libraryGlobalKey)) continue;
        if (seenKeys.add(item.globalKey)) {
          recommendations.add(item);
          if (recommendations.length >= 12) break;
        }
      }
      if (recommendations.length < 12) {
        for (final hub in discoverProvider.hubs) {
          for (final item in hub.items) {
            if (hiddenKeys.contains(item.libraryGlobalKey)) continue;
            if (seenKeys.add(item.globalKey)) {
              recommendations.add(item);
              if (recommendations.length >= 12) break;
            }
          }
          if (recommendations.length >= 12) break;
        }
      }
    }

    if (recommendations.isNotEmpty) {
      final captionBand = MediaCard.gridCaptionBandHeight(context);
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
            child: Row(
              children: [
                Text(
                  'TV 热门片源推荐',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 10),
                V3StatusPill(
                  label: '${recommendations.length} 部精选',
                  color: th?.textMuted ?? scheme.onSurfaceVariant,
                  backgroundColor: th?.surfaceElevated ?? scheme.surfaceContainerHigh,
                  borderColor: th?.outline ?? scheme.outlineVariant,
                  showDot: false,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
          sliver: SliverCrossAxisLayoutBuilder(
            builder: (context, crossAxisExtent) {
              final cols = crossAxisExtent >= 900 ? 4 : 3;
              const spacing = 14.0;
              final colWidth = ((crossAxisExtent - spacing * (cols - 1)) / cols).clamp(110.0, 260.0);
              final mainAxisExtent = (colWidth / 0.675) + captionBand + 2.0;
              return SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: spacing,
                  crossAxisSpacing: spacing,
                  mainAxisExtent: mainAxisExtent,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = recommendations[index];
                    return FocusableMediaCard(
                      key: Key('tv_search_rec_${item.globalKey}'),
                      item: item,
                      viewModeOverride: ViewMode.grid,
                      focusNode: index == 0 ? _tvRightFirstFocusNode : null,
                      onNavigateLeft: index % cols == 0 ? _focusTvKeyboardEntry : null,
                      onBack: _focusTvKeyboardEntry,
                    );
                  },
                  childCount: recommendations.length,
                  addAutomaticKeepAlives: false,
                  addSemanticIndexes: false,
                ),
              );
            },
          ),
        ),
      ];
    }

    LibrariesProvider? librariesProvider;
    try {
      librariesProvider = context.watch<LibrariesProvider?>();
    } on ProviderNotFoundException {
      librariesProvider = null;
    }
    final visibleLibs = (librariesProvider?.libraries ?? const [])
        .where((l) => !hiddenKeys.contains(l.globalKey))
        .toList(growable: false);

    if (visibleLibs.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateMessageWidget(
            message: t.search.searchYourMedia,
            subtitle: t.search.enterTitleActorOrKeyword,
            icon: Symbols.search_rounded,
            iconSize: 64,
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
          child: Text(
            '按媒体库直达',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
        sliver: SliverCrossAxisLayoutBuilder(
          builder: (context, crossAxisExtent) {
            final cols = crossAxisExtent >= 760 ? 3 : 2;
            const gap = 12.0;
            return SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                mainAxisExtent: 64,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final lib = visibleLibs[i];
                  return FocusableWrapper(
                    focusNode: i == 0 ? _tvRightFirstFocusNode : _tvIdleFocusTracker.get('lib_${lib.globalKey}'),
                    borderRadius: 14,
                    disableScale: true,
                    descendantsAreFocusable: false,
                    onSelect: () => MainScreenFocusScope.of(context, listen: false)?.selectLibrary?.call(lib.globalKey),
                    onNavigateLeft: i % cols == 0 ? _focusTvKeyboardEntry : null,
                    onBack: _focusTvKeyboardEntry,
                    child: InkWell(
                      canRequestFocus: false,
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => MainScreenFocusScope.of(context, listen: false)?.selectLibrary?.call(lib.globalKey),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: th?.surface ?? scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: th?.outline ?? scheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: th?.accentSoft ?? accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: AppIcon(
                                ContentTypeHelper.getLibraryIcon(lib.kind.id),
                                size: 19,
                                fill: 1,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                lib.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            AppIcon(Symbols.chevron_right_rounded, size: 18, color: th?.textMuted ?? scheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                childCount: visibleLibs.length,
                addAutomaticKeepAlives: false,
                addSemanticIndexes: false,
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildTvSplitResultsSlivers(BuildContext context) {
    final multiServer = context.watch<MultiServerProvider>();
    final libraries = context.watch<LibrariesProvider>();
    final showServerName = multiServer.totalServerCount > 1;
    final showChips = _showFilterChips;
    final visible = _visibleResults;
    final captionBand = MediaCard.gridCaptionBandHeight(context);

    final segments = <({bool isPerson, List<({int globalIndex, SearchHit hit})> entries})>[];
    for (var i = 0; i < visible.length; i++) {
      final hit = visible[i];
      final isPerson = hit is PersonSearchHit;
      if (segments.isEmpty || segments.last.isPerson != isPerson) {
        segments.add((isPerson: isPerson, entries: [(globalIndex: i, hit: hit)]));
      } else {
        segments.last.entries.add((globalIndex: i, hit: hit));
      }
    }

    final slivers = <Widget>[];
    for (var sIdx = 0; sIdx < segments.length; sIdx++) {
      final seg = segments[sIdx];
      final isFirstSegment = sIdx == 0;
      final isLastSegment = sIdx == segments.length - 1;
      final topPad = isFirstSegment ? (showChips ? 8.0 : 4.0) : 12.0;
      final botPad = isLastSegment ? 48.0 : 4.0;

      if (seg.isPerson) {
        slivers.add(
          SliverPadding(
            padding: EdgeInsets.fromLTRB(24, topPad, 24, botPad),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final entry = seg.entries[i];
                  final person = (entry.hit as PersonSearchHit).person;
                  final isGlobalFirst = entry.globalIndex == 0;
                  return PersonSearchRow(
                    key: Key(person.globalKey),
                    person: person,
                    focusNode: isGlobalFirst ? firstResultFocusNode : null,
                    showServerName: showServerName,
                    onNavigateLeft: _focusTvKeyboardEntry,
                    onNavigateUp: isGlobalFirst ? (showChips ? _focusFilterChips : focusSearchInput) : null,
                  );
                },
                childCount: seg.entries.length,
                addAutomaticKeepAlives: false,
                addSemanticIndexes: false,
              ),
            ),
          ),
        );
      } else {
        final hasSourceStamp = seg.entries.any((e) {
          final item = (e.hit as MediaSearchHit).item;
          return (showServerName && item.serverName != null) || libraries.libraryLabelFor(item) != null;
        });
        slivers.add(
          SliverPadding(
            padding: EdgeInsets.fromLTRB(24, topPad, 24, botPad),
            sliver: SliverCrossAxisLayoutBuilder(
              builder: (context, crossAxisExtent) {
                final cols = crossAxisExtent >= 900 ? 4 : 3;
                const spacing = 14.0;
                final colWidth = ((crossAxisExtent - spacing * (cols - 1)) / cols).clamp(110.0, 260.0);
                final mainAxisExtent = (colWidth / 0.675) + captionBand + (hasSourceStamp ? 18.0 : 2.0);
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: spacing,
                    crossAxisSpacing: spacing,
                    mainAxisExtent: mainAxisExtent,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) {
                      final entry = seg.entries[i];
                      final item = (entry.hit as MediaSearchHit).item;
                      final isGlobalFirst = entry.globalIndex == 0;
                      final isFirstRow = isFirstSegment && i < cols;
                      return FocusableMediaCard(
                        key: Key(item.globalKey),
                        item: item,
                        viewModeOverride: ViewMode.grid,
                        focusNode: isGlobalFirst ? firstResultFocusNode : null,
                        onRefresh: updateItem,
                        onListRefresh: refresh,
                        onNavigateLeft: i % cols == 0 ? _focusTvKeyboardEntry : null,
                        onNavigateUp: isGlobalFirst
                            ? (showChips ? _focusFilterChips : focusSearchInput)
                            : (isFirstRow && showChips ? _focusFilterChips : null),
                        onBack: _focusTvKeyboardEntry,
                        showServerName: showServerName,
                        libraryName: libraries.libraryLabelFor(item),
                      );
                    },
                    childCount: seg.entries.length,
                    addAutomaticKeepAlives: false,
                    addSemanticIndexes: false,
                  ),
                );
              },
            ),
          ),
        );
      }
    }
    return slivers;
  }

  Widget _buildDesktopIdleContent(BuildContext context) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;

    LibrariesProvider? librariesProvider;
    try {
      librariesProvider = context.watch<LibrariesProvider?>();
    } on ProviderNotFoundException {
      librariesProvider = null;
    }
    HiddenLibrariesProvider? hiddenProvider;
    try {
      hiddenProvider = context.watch<HiddenLibrariesProvider?>();
    } on ProviderNotFoundException {
      hiddenProvider = null;
    }
    final hiddenKeys = hiddenProvider?.hiddenLibraryKeys ?? const <String>{};
    final visibleLibs = (librariesProvider?.libraries ?? const [])
        .where((l) => !hiddenKeys.contains(l.globalKey))
        .toList(growable: false);

    return SliverLayoutBuilder(
      builder: (context, sliverConstraints) {
        final contentWidth = (sliverConstraints.crossAxisExtent - 48).clamp(240.0, 920.0);
        const gap = 10.0;
        final cols = contentWidth >= 820 ? 4 : (contentWidth >= 540 ? 3 : 2);
        final cardWidth = ((contentWidth - gap * (cols - 1)) / cols).clamp(150.0, 260.0);

        return SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: th?.accentSoft ?? accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: AppIcon(Symbols.search_rounded, size: 28, color: accent),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      t.search.searchYourMedia,
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t.search.enterTitleActorOrKeyword,
                      style: theme.textTheme.bodyMedium?.copyWith(color: th?.textMuted ?? scheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                    if (_recentSearches.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _buildRecentSearchesBlock(context, maxWidth: 920),
                      ),
                    ],
                    if (visibleLibs.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '按媒体库快速浏览',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: th?.textMuted ?? scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final lib in visibleLibs)
                            Builder(
                              builder: (context) {
                                final serverLabel = lib.serverName?.trim();
                                final showSub = serverLabel != null &&
                                    serverLabel.isNotEmpty &&
                                    serverLabel != '媒体库' &&
                                    serverLabel != '本地媒体库';
                                return _DesktopLibraryJumpCard(
                                  width: cardWidth,
                                  title: lib.title,
                                  subtitle: showSub ? serverLabel : null,
                                  icon: ContentTypeHelper.getLibraryIcon(lib.kind.id),
                                  onTap: () =>
                                      MainScreenFocusScope.of(context, listen: false)?.selectLibrary?.call(lib.globalKey),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktopNonTv = PlatformDetector.isDesktopNonTv(context);
    final hasDesktopTopBar = isDesktopNonTv && DesktopTopBarScope.of(context);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final useTvSplitSearch = PlatformDetector.isTV() && !isDesktopNonTv && viewportWidth >= 760;

    final searchField = SearchInputField(
      controller: searchController,
      focusNode: searchFocusNode,
      debugLabel: searchDebugLabel,
      hintText: t.search.hint,
      tvTextInputController: _tvTextInputController,
      onNavigateLeft: _navigateToSidebar,
      onNavigateRight: useTvSplitSearch ? _focusTvRightPane : null,
      onNavigateDown: useTvSplitSearch
          ? () => _tvIdleFocusTracker.get('hot_0').requestFocus()
          : (searchResults.isNotEmpty && !isSearching
                ? (_showFilterChips ? _focusFilterChips : firstResultFocusNode.requestFocus)
                : (PlatformDetector.isTV() && !hasSearched
                      ? () => _tvIdleFocusTracker.get('hot_0').requestFocus()
                      : null)),
      onEditingComplete: () {
        _recordRecentSearch(searchController.text);
        if (PlatformDetector.isTV()) {
          handleSearchSubmit();
        } else {
          final q = searchController.text.trim();
          if (q.isNotEmpty) unawaited(runSearch(q));
        }
      },
      onBack: () {
        if (searchController.text.isNotEmpty) {
          searchController.clear();
        } else {
          _navigateToSidebar();
        }
      },
    );

    if (useTvSplitSearch) {
      return Scaffold(
        body: SafeArea(
          top: false,
          bottom: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTvKeyboardPane(context, searchField: searchField, width: viewportWidth >= 1100 ? 348.0 : 284.0),
              Expanded(child: _buildTvRightPane(context)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          primary: false,
          slivers: [
            if (!hasDesktopTopBar) DesktopSliverAppBar(title: Text(t.common.search), floating: true),
            SliverToBoxAdapter(
              child: isDesktopNonTv
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 4),
                      child: Center(
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: searchField),
                      ),
                    )
                  : searchField,
            ),
            if (isSearching)
              LoadingIndicatorBox.sliver
            else if (!hasSearched)
              (isDesktopNonTv
                  ? _buildDesktopIdleContent(context)
                  : PlatformDetector.isTV()
                  ? _buildTvIdleContent(context)
                  : SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Builder(
                            builder: (context) {
                              final th = maybeTokens(context);
                              final scheme = Theme.of(context).colorScheme;
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_recentSearches.isNotEmpty) ...[
                                    _buildRecentSearchesBlock(context, maxWidth: 420),
                                    const SizedBox(height: 18),
                                  ],
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 420),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
                                      decoration: BoxDecoration(
                                        color: th?.surface ?? scheme.surface,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: th?.outline ?? scheme.outline),
                                      ),
                                      child: Column(
                                        mainAxisSize: .min,
                                        children: [
                                          Container(
                                            width: 64,
                                            height: 64,
                                            decoration: BoxDecoration(
                                              color: th?.accentSoft ?? scheme.primary.withValues(alpha: 0.14),
                                              shape: BoxShape.circle,
                                            ),
                                            child: AppIcon(
                                              Symbols.search_rounded,
                                              size: 32,
                                              color: th?.accent ?? scheme.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            t.search.searchYourMedia,
                                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: .w700),
                                            textAlign: .center,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            t.search.enterTitleActorOrKeyword,
                                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                              color: th?.textMuted ?? scheme.onSurfaceVariant,
                                            ),
                                            textAlign: .center,
                                          ),
                                          const SizedBox(height: 14),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            alignment: WrapAlignment.center,
                                            children: [
                                              for (final tag in const ['电影', '剧集', '演职员', '跨源聚合'])
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: th?.surfaceElevated ?? scheme.surfaceContainerHigh,
                                                    borderRadius: BorderRadius.circular(999),
                                                    border: Border.all(color: th?.outline ?? scheme.outlineVariant),
                                                  ),
                                                  child: Text(
                                                    tag,
                                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                      color: th?.textMuted ?? scheme.onSurfaceVariant,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ))
            else if (lastSearchFailed)
              SliverFillRemaining(
                child: StateMessageWidget(message: t.explore.searchFailed, icon: Symbols.error_rounded, iconSize: 80),
              )
            else if (searchResults.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    StateMessageWidget(
                      message: t.messages.noResultsFound,
                      subtitle: t.search.tryDifferentTerm,
                      icon: Symbols.search_off_rounded,
                      iconSize: 80,
                    ),
                    if (isDesktopNonTv && searchController.text.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          searchController.clear();
                          setState(_resetFilter);
                          searchFocusNode.requestFocus();
                        },
                        icon: const AppIcon(Symbols.close_rounded, size: 17),
                        label: const Text('清空搜索'),
                      ),
                    ],
                  ],
                ),
              )
            else ...[
              if (_showFilterChips) _buildFilterChips(),
              if (isDesktopNonTv || PlatformDetector.isTV())
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: V3StatusPill(
                        label: _selectedFilter is _AllResults
                            ? '共 ${_visibleResults.length} 条结果'
                            : '共 ${_visibleResults.length} 条结果 · ${_filterLabel(_selectedFilter)}',
                        color: _selectedFilter is _AllResults
                            ? (maybeTokens(context)?.textMuted ?? Theme.of(context).colorScheme.onSurfaceVariant)
                            : (maybeTokens(context)?.accent ?? Theme.of(context).colorScheme.primary),
                        backgroundColor: _selectedFilter is _AllResults
                            ? (maybeTokens(context)?.surfaceElevated ??
                                Theme.of(context).colorScheme.surfaceContainerHigh)
                            : (maybeTokens(context)?.accentSoft ??
                                Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)),
                        borderColor: _selectedFilter is _AllResults
                            ? (maybeTokens(context)?.outline ?? Theme.of(context).colorScheme.outlineVariant)
                            : (maybeTokens(context)?.accentBorder ?? Theme.of(context).colorScheme.primary),
                        showDot: false,
                      ),
                    ),
                  ),
                ),
              _buildResultsList(context),
            ],
            const SliverSystemBottomInset(),
          ],
        ),
      ),
    );
  }
}

final class _SearchUnavailableException implements Exception {
  const _SearchUnavailableException();
}

class _TvSearchKeyButton extends StatelessWidget {
  const _TvSearchKeyButton({
    required this.label,
    required this.focusNode,
    required this.onSelect,
    this.height = 36,
    this.horizontalPadding = 12,
    this.fontSize = 13.5,
    this.borderRadius = 10,
    this.centered = false,
    this.selected = false,
    this.accentText,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onNavigateUp,
    this.onNavigateDown,
    this.onBack,
  });

  final String label;
  final FocusNode focusNode;
  final VoidCallback onSelect;
  final double height;
  final double horizontalPadding;
  final double fontSize;
  final double borderRadius;
  final bool centered;
  final bool selected;
  final Color? accentText;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final th = maybeTokens(context);
    final scheme = Theme.of(context).colorScheme;
    final accent = th?.accent ?? scheme.primary;
    final bgColor = selected
        ? (th?.accentSoft ?? accent.withValues(alpha: 0.16))
        : (th?.surfaceElevated ?? scheme.surfaceContainerHigh);
    final borderColor = selected
        ? (th?.accentBorder ?? accent)
        : (th?.outline ?? scheme.outlineVariant);
    final textColor = accentText ?? (selected ? accent : scheme.onSurface);

    return FocusableWrapper(
      focusNode: focusNode,
      borderRadius: borderRadius,
      disableScale: true,
      descendantsAreFocusable: false,
      semanticLabel: label,
      checked: selected,
      onSelect: onSelect,
      onNavigateLeft: onNavigateLeft,
      onNavigateRight: onNavigateRight,
      onNavigateUp: onNavigateUp,
      onNavigateDown: onNavigateDown,
      onBack: onBack,
      child: InkWell(
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: onSelect,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          alignment: centered ? Alignment.center : null,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: centered ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: centered ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopLibraryJumpCard extends StatefulWidget {
  const _DesktopLibraryJumpCard({
    required this.width,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final double width;
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_DesktopLibraryJumpCard> createState() => _DesktopLibraryJumpCardState();
}

class _DesktopLibraryJumpCardState extends State<_DesktopLibraryJumpCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: widget.width,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered ? (th?.surfaceElevated ?? scheme.surfaceContainerHigh) : (th?.surface ?? scheme.surfaceContainerLow),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hovered ? (th?.outlineStrong ?? scheme.outline) : (th?.outline ?? scheme.outlineVariant),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: th?.accentSoft ?? accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AppIcon(widget.icon, size: 18, fill: 1, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    if (widget.subtitle != null)
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(color: th?.textMuted ?? scheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              AppIcon(
                Symbols.chevron_right_rounded,
                size: 17,
                color: _hovered ? accent : (th?.textMuted ?? scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One chip of the search results filter strip.
sealed class _SearchFilter {
  const _SearchFilter();
}

final class _AllResults extends _SearchFilter {
  const _AllResults();
}

final class _KindResults extends _SearchFilter {
  final MediaKind kind;

  const _KindResults(this.kind);

  @override
  bool operator ==(Object other) => other is _KindResults && other.kind == kind;

  @override
  int get hashCode => kind.hashCode;
}

final class _PeopleResults extends _SearchFilter {
  const _PeopleResults();
}
