import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../storage/smb_lan_discovery.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import 'mount_form_widgets.dart';

/// Lists SMB servers found on the local network so a new mount can be filled
/// from a tap instead of a typed address.
///
/// Discovery starts when the card appears (only on the add form) and is
/// bounded, so the form never waits on it: the host field above stays fully
/// usable while the scan runs, and an empty result is stated, not surfaced as
/// an error.
class SmbLanDiscoveryCard extends StatefulWidget {
  const SmbLanDiscoveryCard({super.key, required this.onSelect});

  /// Called with the address of the device the user picked.
  final ValueChanged<String> onSelect;

  @override
  State<SmbLanDiscoveryCard> createState() => _SmbLanDiscoveryCardState();
}

class _SmbLanDiscoveryCardState extends State<SmbLanDiscoveryCard> {
  List<SmbLanDevice> _devices = const [];
  bool _scanning = false;
  bool _scanned = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _scan() async {
    if (_scanning || _disposed) return;
    setState(() => _scanning = true);
    final devices = await SmbLanDiscovery.discover();
    if (_disposed || !mounted) return;
    setState(() {
      _devices = devices;
      _scanning = false;
      _scanned = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: MountSectionTitle(t.storage.lanDevices, topPadding: 0)),
            IconButton(
              tooltip: t.common.refresh,
              onPressed: _scanning ? null : _scan,
              icon: const AppIcon(Symbols.refresh_rounded, size: 18),
            ),
          ],
        ),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: _buildBody(theme),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_scanning && !_scanned) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(
          children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                t.storage.lanScanning,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }
    if (_devices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Text(
          t.storage.lanScanEmpty,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < _devices.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          FocusableListTile(
            leading: const AppIcon(Symbols.dns_rounded, fill: 1),
            title: Text(_devices[i].label, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(_devices[i].host),
            trailing: const AppIcon(Symbols.add_rounded),
            onTap: () => widget.onSelect(_devices[i].host),
          ),
        ],
      ],
    );
  }
}
