import 'package:drift/drift.dart' show Variable, TableUpdate, TableUpdateQuery;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../database/app_database.dart';
import '../../connection/connection.dart';
import '../../connection/connection_registry.dart';
import '../../library/member_source_store.dart';
import '../../media/media_browser_dialect.dart';
import '../../profiles/profile.dart';
import '../../session/app_session_controller.dart';
import '../../utils/dialogs.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/backend_badge.dart';
import '../storage/storage_visuals.dart';
import 'add_jellyfin_screen.dart';

/// A synced bookmark becomes playable once this device obtains its own token.
class RestoredServerConnections extends StatefulWidget {
  const RestoredServerConnections({super.key, this.profile, this.builder});
  final Profile? profile;
  final Widget Function(List<Widget>? rows)? builder;

  @override
  State<RestoredServerConnections> createState() => _RestoredServerConnectionsState();
}

class _RestoredServerConnectionsState extends State<RestoredServerConnections> {
  AppDatabase? _db;
  Stream<Set<TableUpdate>>? _changes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final db = context.read<AppDatabase?>();
    if (_db == db) return;
    _db = db;
    _changes = db?.tableUpdates(
      const TableUpdateQuery.allOf([
        TableUpdateQuery.onTableName(MemberSourceStore.table),
        TableUpdateQuery.onTableName('profile_connections'),
        TableUpdateQuery.onTableName('connections'),
      ]),
    );
  }

  Future<List<Map<String, dynamic>>> _pending(String scope) async {
    final db = _db!;
    final entries = await MemberSourceStore(db).list(scope, 'connection');
    final profile = widget.profile;
    if (profile == null) return entries;
    final linked = await db
        .customSelect(
          'SELECT connection_id FROM profile_connections WHERE profile_id=?',
          variables: [Variable.withString(profile.id)],
        )
        .get();
    final ids = linked.map((r) => r.read<String>('connection_id')).toSet();
    final authorized = {
      for (final connection in (await ConnectionRegistry(db).list()).whereType<JellyfinConnection>())
        if (ids.contains(connection.id) && connection.accessToken.isNotEmpty) connection.id: connection,
    };
    return entries.where((entry) {
      final local = authorized[entry['id']];
      final urls = (entry['urls'] as List).cast<String>().toSet();
      return local == null ||
          local.baseUrls.length != urls.length ||
          !urls.containsAll(local.baseUrls.map(MemberSourceStore.bookmarkUrl));
    }).toList();
  }

  Widget _buildRows(List<Widget>? rows) {
    if (widget.builder case final builder?) return builder(rows);
    if (rows == null || rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<AppSessionController?>()?.selfHostedSession?.scopeKey;
    if (scope == null || _db == null) return _buildRows(const []);
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: colors.textMuted);
    return StreamBuilder(
      key: ValueKey((scope, widget.profile?.id)),
      stream: _changes,
      builder: (context, _) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _pending(scope),
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) return _buildRows(null);
          return _buildRows([
            for (final entry in snapshot.data ?? const <Map<String, dynamic>>[])
              () {
                final dialect = entry['kind'] == 'emby' ? MediaBrowserDialect.emby : MediaBrowserDialect.jellyfin;
                final urls = List<String>.from(entry['urls'] as List);
                return Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: colors.outline),
                    borderRadius: const BorderRadius.all(Radius.circular(16)),
                  ),
                  child: InkWell(
                    onTap: () async {
                      final added = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => AddJellyfinScreen(
                            targetProfile: widget.profile,
                            dialect: dialect,
                            initialUrls: urls,
                            initialUsername: entry['username'] as String,
                            expectedServerId: entry['server'] as String,
                            expectedUserId: entry['user'] as String,
                            accountScope: scope,
                          ),
                        ),
                      );
                      if (added == true && mounted) setState(() {});
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
                      child: Row(
                        children: [
                          BackendIconBadge(backend: dialect.backend, size: 44),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        entry['name'] as String,
                                        style: theme.textTheme.titleMedium,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.secondaryContainer,
                                          borderRadius: const BorderRadius.all(Radius.circular(999)),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          child: Text(
                                            '待授权',
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              color: theme.colorScheme.onSecondaryContainer,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(dialect.productName, style: muted),
                                Text(
                                  '${entry['username']} · 此设备待授权',
                                  style: muted,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (urls.isNotEmpty)
                                  Text(urls.first, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: AppIcon(Symbols.delete_outline_rounded, color: theme.colorScheme.error),
                            tooltip: '移除账号中的连接',
                            onPressed: () async {
                              final ok = await showConfirmDialog(
                                context,
                                title: '移除服务器连接',
                                message: '从此账号同步的服务器列表移除该连接？',
                                confirmText: '移除',
                                isDestructive: true,
                              );
                              if (ok && mounted) {
                                await MemberSourceStore(
                                  _db!,
                                ).put('connection', entry['id'] as String, null, expectedScope: scope);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }(),
          ]);
        },
      ),
    );
  }
}
