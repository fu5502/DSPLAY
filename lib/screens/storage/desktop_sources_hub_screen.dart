import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../theme/mono_tokens.dart';
import '../../widgets/app_icon.dart';
import '../settings/add_connection_screen.dart';
import '../profile/profile_detail_screen.dart';
import 'library_preview_screen.dart';
import 'mount_edit_screen.dart';
import 'mounts_screen.dart';

/// Unified Desktop sources hub combining storage mounts and external media servers.
class DesktopSourcesHubScreen extends StatefulWidget {
  const DesktopSourcesHubScreen({super.key, this.initialIndex = 0, this.embedded = false});

  final int initialIndex;
  final bool embedded;

  @override
  State<DesktopSourcesHubScreen> createState() => _DesktopSourcesHubScreenState();
}

class _DesktopSourcesHubScreenState extends State<DesktopSourcesHubScreen> {
  late int _segmentIndex = widget.initialIndex.clamp(0, 1);

  void _openAddMount(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MountEditScreen()));
  }

  void _openAddServer(BuildContext context) {
    ActiveProfileProvider? activeProfile;
    try {
      activeProfile = context.read<ActiveProfileProvider?>();
    } on ProviderNotFoundException {
      activeProfile = null;
    }
    final profile = activeProfile?.active;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddConnectionScreen(targetProfile: profile, mediaBrowserOnly: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = maybeTokens(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = th?.accent ?? scheme.primary;

    Widget segmentButton(int idx, IconData icon, String label) {
      final active = _segmentIndex == idx;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: active ? null : () => setState(() => _segmentIndex = idx),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? (th?.accentSoft ?? accent.withValues(alpha: 0.14)) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(
                icon,
                size: 16,
                fill: active ? 1 : 0,
                color: active ? accent : (th?.textMuted ?? scheme.onSurfaceVariant),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? accent : (th?.textMuted ?? scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: th?.glass ?? scheme.surface,
                border: Border(bottom: BorderSide(color: th?.outline ?? scheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  if (!widget.embedded) ...[
                    IconButton(
                      tooltip: t.common.back,
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const AppIcon(Symbols.arrow_back_rounded),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '片源与服务器',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: 18),
                  ],
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: th?.surfaceElevated ?? scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: th?.outline ?? scheme.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        segmentButton(0, Symbols.hard_drive_rounded, '网盘 / 本地挂载'),
                        segmentButton(1, Symbols.dns_rounded, '外部媒体服务器'),
                      ],
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LibraryPreviewScreen(initialTab: LibraryPreviewScreen.unmatchedTab),
                        ),
                      );
                    },
                    icon: const AppIcon(Symbols.rule_folder_rounded, size: 17),
                    label: const Text('未匹配文件'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _segmentIndex == 0 ? () => _openAddMount(context) : () => _openAddServer(context),
                    icon: const AppIcon(Symbols.add_rounded, size: 18),
                    label: Text(_segmentIndex == 0 ? t.storage.addMount : t.connections.addConnection),
                  ),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _segmentIndex,
                children: const [
                  MountsScreen(embedded: true, desktopTwoColumn: true),
                  ServerConnectionsScreen(embedded: true, desktopTwoColumn: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
