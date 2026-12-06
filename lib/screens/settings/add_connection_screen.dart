import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../focus/focusable_wrapper.dart';
import '../../i18n/strings.g.dart';
import '../../media/media_backend.dart';
import '../../media/media_browser_dialect.dart';
import '../../profiles/profile.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/backend_badge.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/source_settings_page.dart';
import '../profile/borrow_connection_screen.dart';
import '../storage/storage_visuals.dart';
import 'add_jellyfin_screen.dart';
import 'restored_server_connections.dart';

/// Picker shown when the user taps "Add connection" / "Add external server".
///
/// Mirrors [MountEditScreen]'s type picker: centered 640px layout, responsive
/// 2-column grid on wide screens, and tinted brand cards for Emby / Jellyfin.
///
/// Pops with `true` after the underlying flow succeeds so the parent list
/// refreshes; pops with `null` (the default) when the user backs out.
class AddConnectionScreen extends StatefulWidget {
  final Profile? targetProfile;
  final bool mediaBrowserOnly;

  const AddConnectionScreen({super.key, this.targetProfile, this.mediaBrowserOnly = false});

  @override
  State<AddConnectionScreen> createState() => _AddConnectionScreenState();
}

class _AddConnectionScreenState extends State<AddConnectionScreen> {
  final List<FocusNode> _focusNodes = [];

  int get _optionCount => (widget.targetProfile != null && !widget.mediaBrowserOnly) ? 3 : 2;

  @override
  void initState() {
    super.initState();
    _syncFocusNodes();
  }

  @override
  void didUpdateWidget(covariant AddConnectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFocusNodes();
  }

  void _syncFocusNodes() {
    while (_focusNodes.length < _optionCount) {
      _focusNodes.add(FocusNode(debugLabel: 'AddConnection:Option${_focusNodes.length}'));
    }
    while (_focusNodes.length > _optionCount) {
      _focusNodes.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  List<_BackendOption> _buildOptions() {
    final targetProfile = widget.targetProfile;
    final scoped = targetProfile != null;
    const embyDialect = MediaBrowserDialect.emby;
    const jellyfinDialect = MediaBrowserDialect.jellyfin;
    return [
      _BackendOption(
        backend: MediaBackend.emby,
        title: t.addServer.connectToMediaBrowserCard(product: embyDialect.productName),
        subtitle: scoped
            ? t.addServer.connectToMediaBrowserCardSubtitleScoped(
                product: embyDialect.productName,
                name: targetProfile.displayName,
              )
            : t.addServer.connectToMediaBrowserCardSubtitle,
        builder: (_) => AddJellyfinScreen(targetProfile: targetProfile, dialect: embyDialect),
      ),
      _BackendOption(
        backend: MediaBackend.jellyfin,
        title: t.addServer.connectToMediaBrowserCard(product: jellyfinDialect.productName),
        subtitle: scoped
            ? t.addServer.connectToMediaBrowserCardSubtitleScoped(
                product: jellyfinDialect.productName,
                name: targetProfile.displayName,
              )
            : t.addServer.connectToMediaBrowserCardSubtitle,
        builder: (_) => AddJellyfinScreen(targetProfile: targetProfile, dialect: jellyfinDialect),
      ),
      if (scoped && !widget.mediaBrowserOnly)
        _BackendOption(
          backend: null,
          title: t.addServer.borrowFromAnotherProfile,
          subtitle: t.addServer.borrowFromAnotherProfileSubtitle,
          builder: (_) => BorrowConnectionScreen(targetProfile: targetProfile),
        ),
    ];
  }

  Future<void> _openOption(_BackendOption option) async {
    final added = await Navigator.push<bool>(context, MaterialPageRoute(builder: option.builder));
    if (added == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final targetProfile = widget.targetProfile;
    final scoped = targetProfile != null;
    final options = _buildOptions();

    final titleText = widget.mediaBrowserOnly
        ? '选择服务器类型'
        : (scoped
              ? t.addServer.addConnectionTitleScoped(name: targetProfile.displayName)
              : t.addServer.addConnectionTitle);

    return FocusedScrollScaffold(
      title: Text(titleText),
      slivers: [
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final sidePadding =
                16.0 + math.max(0.0, (constraints.crossAxisExtent - SourceSettingsPage.contentMaxWidth) / 2);
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(sidePadding, 4, sidePadding, 28),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (widget.mediaBrowserOnly) RestoredServerConnections(profile: targetProfile),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                    child: Text(
                      '外部媒体服务器',
                      style: theme.textTheme.labelLarge?.copyWith(color: colors.textMuted, fontWeight: FontWeight.w600),
                    ),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoColumns = !PlatformDetector.isPhone(context) && constraints.maxWidth >= 500;
                      Widget buildCard(int i) {
                        final option = options[i];
                        return _ServerOptionCard(
                          focusNode: _focusNodes[i],
                          backend: option.backend,
                          title: option.title,
                          subtitle: option.subtitle,
                          onNavigateUp: i > 0 ? () => _focusNodes[i - 1].requestFocus() : null,
                          onNavigateDown: i + 1 < options.length ? () => _focusNodes[i + 1].requestFocus() : null,
                          onNavigateLeft: twoColumns && i.isOdd ? () => _focusNodes[i - 1].requestFocus() : null,
                          onNavigateRight: twoColumns && i.isEven && i + 1 < options.length
                              ? () => _focusNodes[i + 1].requestFocus()
                              : null,
                          onTap: () => _openOption(option),
                        );
                      }

                      if (!twoColumns) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < options.length; i++) ...[
                              if (i > 0) const SizedBox(height: 10),
                              buildCard(i),
                            ],
                          ],
                        );
                      }
                      const gap = 10.0;
                      final rows = <Widget>[];
                      for (var i = 0; i < options.length; i += 2) {
                        final first = buildCard(i);
                        final second = i + 1 < options.length ? buildCard(i + 1) : null;
                        rows.add(
                          Padding(
                            padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: first),
                                  const SizedBox(width: gap),
                                  Expanded(child: second ?? const SizedBox.shrink()),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                      return Column(children: rows);
                    },
                  ),
                ]),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _BackendOption {
  /// Null for the borrow option (renders a share icon instead of a badge).
  final MediaBackend? backend;
  final String title;
  final String subtitle;
  final WidgetBuilder builder;

  const _BackendOption({required this.backend, required this.title, required this.subtitle, required this.builder});
}

class _ServerOptionCard extends StatelessWidget {
  final FocusNode focusNode;
  final MediaBackend? backend;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;

  const _ServerOptionCard({
    required this.focusNode,
    required this.backend,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onNavigateUp,
    this.onNavigateDown,
    this.onNavigateLeft,
    this.onNavigateRight,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final radius = BorderRadius.circular(14);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outline),
        borderRadius: radius,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: FocusableWrapper(
          focusNode: focusNode,
          disableScale: true,
          useBackgroundFocus: true,
          borderRadii: radius,
          descendantsAreFocusable: false,
          onNavigateUp: onNavigateUp,
          onNavigateDown: onNavigateDown,
          onNavigateLeft: onNavigateLeft,
          onNavigateRight: onNavigateRight,
          onSelect: onTap,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  backend != null ? BackendIconBadge(backend: backend!, size: 44) : const _NeutralOptionIconBadge(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.textMuted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  AppIcon(Symbols.chevron_right_rounded, size: 20, color: colors.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NeutralOptionIconBadge extends StatelessWidget {
  const _NeutralOptionIconBadge();

  @override
  Widget build(BuildContext context) {
    final tint = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const double size = 44;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.16 : 0.11),
        border: Border.all(color: tint.withValues(alpha: isDark ? 0.30 : 0.22)),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: const SizedBox.square(
        dimension: size,
        child: Center(child: AppIcon(Symbols.share_rounded, size: size * 0.52, fill: 1)),
      ),
    );
  }
}
