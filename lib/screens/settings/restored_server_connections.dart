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

  Widget _buildRows(List<Widget>? rows) => widget.builder?.call(rows) ?? Column(children: rows ?? const []);

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<AppSessionController?>()?.selfHostedSession?.scopeKey;
    if (scope == null || _db == null) return _buildRows(const []);
    return StreamBuilder(
      key: ValueKey((scope, widget.profile?.id)),
      stream: _changes,
      builder: (context, _) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _pending(scope),
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) return _buildRows(null);
          return _buildRows([
            for (final entry in snapshot.data ?? const <Map<String, dynamic>>[])
              ListTile(
                title: Text(entry['name'] as String),
                subtitle: Text('${entry['username']} · 此设备待授权'),
                onTap: () async {
                  final added = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => AddJellyfinScreen(
                        targetProfile: widget.profile,
                        dialect: entry['kind'] == 'emby' ? MediaBrowserDialect.emby : MediaBrowserDialect.jellyfin,
                        initialUrls: List<String>.from(entry['urls'] as List),
                        initialUsername: entry['username'] as String,
                        expectedServerId: entry['server'] as String,
                        expectedUserId: entry['user'] as String,
                        accountScope: scope,
                      ),
                    ),
                  );
                  if (added == true && mounted) setState(() {});
                },
                trailing: IconButton(
                  icon: const AppIcon(Symbols.delete_rounded),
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
              ),
          ]);
        },
      ),
    );
  }
}
