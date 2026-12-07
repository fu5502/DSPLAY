import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../library/library_scan_service.dart';
import '../../library_cloud/cloud_mount_mirror.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../storage/mount_manager.dart';
import '../../storage/storage_mount.dart';
import '../../theme/mono_tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/desktop_top_bar.dart';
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
  LibraryScanService? _observedScans;
  Future<({int queued, int unmatched})>? _pendingCountsFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    LibraryScanService? scans;
    try {
      scans = context.read<LibraryScanService?>();
    } on ProviderNotFoundException {
      scans = null;
    }
    if (!identical(scans, _observedScans)) {
      _observedScans?.removeListener(_onScansChanged);
      _observedScans = scans;
      _observedScans?.addListener(_onScansChanged);
      _pendingCountsFuture = scans?.repository.pendingCounts();
    }
  }

  @override
  void dispose() {
    _observedScans?.removeListener(_onScansChanged);
    super.dispose();
  }

  void _onScansChanged() {
    final scans = _observedScans;
    if (!mounted || scans == null) return;
    setState(() {
      _pendingCountsFuture = scans.repository.pendingCounts();
    });
  }

  void _openAddMount(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: t.storage.addMount),
        builder: (_) => const MountEditScreen(),
      ),
    );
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
        settings: RouteSettings(name: t.connections.addConnection),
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

    final MountManager? mountManager = () {
      try {
        return context.read<MountManager?>();
      } on ProviderNotFoundException {
        return null;
      }
    }();
    final MultiServerProvider? multiServer = () {
      try {
        return context.watch<MultiServerProvider?>();
      } on ProviderNotFoundException {
        return null;
      }
    }();
    final serverCount = multiServer?.totalServerCount ?? 0;

    Widget segmentButton(int idx, IconData icon, String label, {int? count}) {
      final active = _segmentIndex == idx;
      final fullLabel = count != null && count > 0 ? '$label ($count)' : label;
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
                fullLabel,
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

    Widget buildSegments(int? mountCount) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        segmentButton(0, Symbols.hard_drive_rounded, '网盘 / 本地挂载', count: mountCount),
        segmentButton(1, Symbols.dns_rounded, '外部媒体服务器', count: serverCount),
      ],
    );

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
                  if (!widget.embedded && !DesktopTopBarScope.isActive(context)) ...[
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
                    child: mountManager == null
                        ? buildSegments(null)
                        : StreamBuilder<List<StorageMount>>(
                            stream: mountManager.registry.watch(),
                            builder: (context, snapshot) {
                              final allMounts = snapshot.data ?? const <StorageMount>[];
                              final originals = allMounts
                                  .where((m) => !m.id.startsWith('member:'))
                                  .map((m) => m.id)
                                  .toSet();
                              final visibleCount = allMounts
                                  .where(
                                    (m) =>
                                        !(m.id.startsWith('member:') && m.kind == StorageKind.local) &&
                                        !CloudMountMirror.isCloudMountId(m.id) &&
                                        !originals.contains(m.configString('originalMountId')),
                                  )
                                  .length;
                              return buildSegments(snapshot.hasData ? visibleCount : null);
                            },
                          ),
                  ),
                  const Spacer(),
                  FutureBuilder<({int queued, int unmatched})>(
                    future: _pendingCountsFuture,
                    builder: (context, snapshot) {
                      final pending = snapshot.data == null
                          ? 0
                          : (snapshot.data!.unmatched + snapshot.data!.queued);
                      final warnColor = th?.warn ?? const Color(0xFFF59E0B);
                      return OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              settings: RouteSettings(name: t.storage.scanResults),
                              builder: (_) => LibraryPreviewScreen(initialTab: LibraryPreviewScreen.unmatchedTab),
                            ),
                          );
                        },
                        icon: AppIcon(
                          Symbols.rule_folder_rounded,
                          size: 17,
                          color: pending > 0 ? warnColor : null,
                        ),
                        label: Text(pending > 0 ? '未匹配文件 ($pending)' : '未匹配文件'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: pending > 0 ? warnColor : null,
                          side: pending > 0 ? BorderSide(color: warnColor.withValues(alpha: 0.45)) : null,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      );
                    },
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
