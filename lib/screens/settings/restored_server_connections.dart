import 'package:drift/drift.dart' show Variable, TableUpdate, TableUpdateQuery;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../database/app_database.dart';
import '../../connection/connection.dart';
import '../../connection/connection_registry.dart';
import '../../library/member_source_store.dart';
import '../../media/media_browser_dialect.dart';
import '../../profiles/active_profile_binder.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../profiles/profile_connection.dart';
import '../../session/app_session_controller.dart';
import '../../services/storage_service.dart';
import '../../utils/app_logger.dart';
import '../../utils/dialogs.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/backend_badge.dart';
import '../storage/storage_visuals.dart';
import 'add_jellyfin_screen.dart';
import 'connection_persistence.dart';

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

  /// A bookmark written by another client (or an older version) can miss a
  /// field; one bad row must not take the whole restore list down.
  static bool _isUsableBookmark(Map<String, dynamic> entry) =>
      entry['id'] is String &&
      entry['name'] is String &&
      entry['urls'] is List &&
      (entry['urls'] as List).every((url) => url is String) &&
      entry['username'] is String &&
      entry['server'] is String &&
      entry['user'] is String;

  Future<List<_RestoredConnection>> _pending(String scope) async {
    final db = _db!;
    final sources = MemberSourceStore(db);
    final entries = (await sources.list(scope, 'connection')).where(_isUsableBookmark).toList();
    final authorizations = await sources.authorizations(scope);
    final profile = widget.profile;
    final ids = <String>{};
    if (profile != null) {
      final linked = await db
          .customSelect(
            'SELECT connection_id FROM profile_connections WHERE profile_id=?',
            variables: [Variable.withString(profile.id)],
          )
          .get();
      ids.addAll(linked.map((r) => r.read<String>('connection_id')));
    }
    final authorized = {
      for (final connection in (await ConnectionRegistry(db).list()).whereType<JellyfinConnection>())
        if ((profile == null || ids.contains(connection.id)) && connection.accessToken.isNotEmpty)
          connection.id: connection,
    };
    return [
      for (final entry in entries)
        if (switch (authorized[entry['id']]) {
          final local? =>
            local.baseUrls.length != (entry['urls'] as List).length ||
                !((entry['urls'] as List).cast<String>()).toSet().containsAll(
                  local.baseUrls.map(MemberSourceStore.bookmarkUrl),
                ),
          null => true,
        })
          _RestoredConnection(entry, authorizations[entry['id']]),
    ];
  }

  /// Applies a synced authorization without asking for a password: the token in
  /// the record is the one this account already signed in with on another
  /// device.
  ///
  /// Returns false when the record is unusable (missing token, different
  /// account, no profile), so the caller falls back to the add-server screen.
  Future<bool> _enableSynced(_RestoredConnection item, String scope) async {
    final payload = item.authorization?['connection'];
    if (payload is! Map) return false;
    if (context.read<AppSessionController?>()?.selfHostedSession?.scopeKey != scope) return false;
    final dialect = item.dialect;
    final identity = JellyfinConnection.fromConfigJson(
      id: item.bookmark['id'] as String,
      json: Map<String, Object?>.from(payload),
      createdAt: DateTime.now(),
      dialect: dialect,
    );
    if (identity.accessToken.isEmpty || identity.baseUrls.isEmpty) return false;
    // The bookmark remembers which server and user this token belongs to. A
    // stale record (re-assigned LAN address, replaced server) must fall back to
    // the sign-in screen instead of sending the token to whichever host now
    // answers on the saved address.
    if (item.bookmark['server'] case final String machine when machine.isNotEmpty) {
      if (machine != identity.serverMachineId) return false;
    }
    if (item.bookmark['user'] case final String user when user.isNotEmpty) {
      if (user != identity.userId) return false;
    }
    // Every install presents its own device id to the server: inheriting the
    // other device's id makes play sessions and remote control collide.
    final storage = await StorageService.getInstance();
    final connection = identity.copyWith(deviceId: await storage.getOrCreateClientIdentifier());
    if (!mounted) return false;
    final activeProvider = context.read<ActiveProfileProvider>();
    await activeProvider.initialize();
    if (!mounted) return false;
    if (context.read<AppSessionController?>()?.selfHostedSession?.scopeKey != scope) return false;
    final profile = widget.profile ?? activeProvider.active;
    if (profile == null) return false;
    await persistAndBindConnection(
      context: context,
      connection: connection,
      bindToProfile: ProfileConnection(
        profileId: profile.id,
        connectionId: connection.id,
        userToken: connection.accessToken,
        userIdentifier: connection.userId,
        tokenAcquiredAt: DateTime.now(),
      ),
    );
    if (!mounted) return false;
    if (profile.id == activeProvider.activeId) {
      await context.read<ActiveProfileBinder>().rebindIfActive(profile.id);
    }
    return true;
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
      builder: (context, _) => FutureBuilder<List<_RestoredConnection>>(
        future: _pending(scope),
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) return _buildRows(null);
          return _buildRows([
            for (final item in snapshot.data ?? const <_RestoredConnection>[])
              () {
                final entry = item.bookmark;
                final dialect = item.dialect;
                final urls = List<String>.from(entry['urls'] as List);
                final synced = item.authorization != null;
                return Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: colors.outline),
                    borderRadius: const BorderRadius.all(Radius.circular(16)),
                  ),
                  child: InkWell(
                    onTap: () async {
                      if (synced) {
                        try {
                          if (await _enableSynced(item, scope)) {
                            if (mounted) setState(() {});
                            return;
                          }
                        } catch (error, stackTrace) {
                          appLogger.w(
                            'Could not enable the synced authorization for ${entry['id']}',
                            error: error,
                            stackTrace: stackTrace,
                          );
                        }
                        if (!context.mounted) return;
                      }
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
                                            synced ? '已同步授权' : '待授权',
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
                                  '${entry['username']} · ${synced ? '点按启用' : '此设备待授权'}',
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
                                final sources = MemberSourceStore(_db!);
                                final id = entry['id'] as String;
                                await sources.put('connection', id, null, expectedScope: scope);
                                // The credential must not outlive the bookmark.
                                await sources.put('authorization', id, null, expectedScope: scope);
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

/// A synced server bookmark plus the token-bearing authorization the account
/// may also hold for it.
class _RestoredConnection {
  const _RestoredConnection(this.bookmark, this.authorization);

  final Map<String, dynamic> bookmark;
  final Map<String, dynamic>? authorization;

  MediaBrowserDialect get dialect =>
      bookmark['kind'] == 'emby' ? MediaBrowserDialect.emby : MediaBrowserDialect.jellyfin;
}
