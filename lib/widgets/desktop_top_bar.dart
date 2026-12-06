import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../screens/ttplay_admin/ttplay_admin_guard.dart';
import '../services/device_performance.dart';
import '../services/music/music_playback_service.dart';
import '../theme/mono_tokens.dart';
import '../theme/v3_surfaces.dart';
import 'account_avatar.dart';
import 'app_icon.dart';
import 'library_status_indicator.dart';

/// Marks subtrees hosted inside [MainScreen]'s Desktop unified top bar so child
/// tabs can omit duplicate title-only AppBars while remaining self-contained in
/// standalone widget tests or pushed routes.
class DesktopTopBarScope extends InheritedWidget {
  const DesktopTopBarScope({super.key, required this.hasTopBar, required super.child});

  final bool hasTopBar;

  static bool of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DesktopTopBarScope>()?.hasTopBar ?? false;
  }

  @override
  bool updateShouldNotify(DesktopTopBarScope oldWidget) => oldWidget.hasTopBar != hasTopBar;
}

/// Unified translucent Desktop command/header bar shown above the content
/// stack in [MainScreen] (matching `desktop-tv-v3-cn` `.d-win-bar`).
class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({
    super.key,
    required this.title,
    this.showBack = false,
    this.onBack,
    required this.onOpenSearch,
    required this.onRefresh,
    required this.onOpenSources,
    this.onOpenMusic,
    required this.onOpenAccount,
  });

  final String title;
  final bool showBack;
  final VoidCallback? onBack;
  final VoidCallback onOpenSearch;
  final VoidCallback onRefresh;
  final VoidCallback onOpenSources;
  final VoidCallback? onOpenMusic;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    final tTokens = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = maybeWatchAppSession(context)?.selfHostedSession;
    final binder = maybeWatchTtplayBinder(context);
    final syncing = binder?.isCloudProjectionSyncing == true;

    MusicPlaybackService? musicService;
    try {
      musicService = context.watch<MusicPlaybackService?>();
    } on ProviderNotFoundException {
      musicService = null;
    }
    final hasMusic = musicService?.currentTrack != null && onOpenMusic != null;

    final statusLabel = syncing ? '同步中…' : (session != null ? '云端已对齐' : '本地库模式');
    final statusColor = syncing
        ? (tTokens?.info ?? scheme.primary)
        : (session != null ? (tTokens?.good ?? Colors.green) : (tTokens?.textMuted ?? scheme.onSurfaceVariant));

    final bar = Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: tTokens?.glass ?? scheme.surface.withValues(alpha: 0.86),
        border: Border(bottom: BorderSide(color: tTokens?.outline ?? scheme.outlineVariant)),
      ),
      child: ExcludeFocus(
        child: Row(
          children: [
            if (showBack && onBack != null) ...[
              _BarIconButton(icon: Symbols.arrow_back_rounded, tooltip: '返回', onPressed: onBack!),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 10),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onOpenAccount,
              child: V3StatusPill(label: statusLabel, color: statusColor),
            ),
            const SizedBox(width: 10),
            const Flexible(child: LibraryStatusIndicator()),
            const SizedBox(width: 8),
            _SearchPillButton(onTap: onOpenSearch),
            const SizedBox(width: 8),
            _BarIconButton(icon: Symbols.refresh_rounded, tooltip: t.common.refresh, onPressed: onRefresh),
            const SizedBox(width: 6),
            _BarIconButton(icon: Symbols.dns_rounded, tooltip: '片源与服务器', onPressed: onOpenSources),
            if (hasMusic) ...[
              const SizedBox(width: 6),
              _BarIconButton(icon: Symbols.music_note_rounded, tooltip: '音频正在播放', onPressed: onOpenMusic!),
            ],
            const SizedBox(width: 6),
            Tooltip(
              message: session != null ? '账号与同步设置' : '扫码或账号登录',
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onOpenAccount,
                child: session != null
                    ? Padding(padding: const EdgeInsets.all(2), child: AccountAvatar(session: session, radius: 13))
                    : Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tTokens?.surfaceElevated ?? scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tTokens?.outline ?? scheme.outlineVariant),
                        ),
                        child: const AppIcon(Symbols.qr_code_scanner_rounded, size: 16),
                      ),
              ),
            ),
          ],
        ),
      ),
    );

    if (DevicePerformance.isReduced) return bar;
    return ClipRect(
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16), child: bar),
    );
  }
}

class _SearchPillButton extends StatelessWidget {
  const _SearchPillButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tTokens = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Material(
          color: tTokens?.surface ?? scheme.surface,
          shape: StadiumBorder(side: BorderSide(color: tTokens?.outline ?? scheme.outlineVariant)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 244,
              height: 31,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  AppIcon(Symbols.search_rounded, size: 15, color: tTokens?.textMuted ?? scheme.onSurfaceVariant),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '搜索片名、演员或片源…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: tTokens?.textMuted ?? scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: (tTokens?.text ?? scheme.onSurface).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Ctrl K',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: tTokens?.textMuted ?? scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BarIconButton extends StatelessWidget {
  const _BarIconButton({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tTokens = maybeTokens(context);
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: tTokens?.surfaceElevated ?? scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: tTokens?.outline ?? scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(width: 30, height: 30, child: Center(child: AppIcon(icon, size: 16))),
        ),
      ),
    );
  }
}
