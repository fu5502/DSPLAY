import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/database/app_database.dart';
import 'package:ttplay/library/local_library_client.dart';
import 'package:ttplay/models/sync_config_entry.dart';
import 'package:ttplay/services/sync_config_store.dart';

class _RecordingKvBridge extends LocalCloudUserDataBridge {
  final puts = <({String scope, String namespace, String key, Map<String, dynamic> value, String? workKey})>[];
  final deletes = <({String scope, String namespace, String key})>[];
  bool shouldThrow = false;

  @override
  Future<void> pushProgress({
    required String workKey,
    int seasonNumber = 0,
    int episodeNumber = 0,
    required int positionMs,
    int? durationMs,
    bool? watched,
  }) async {}

  @override
  Future<void> pushFavorite({required String workKey, required bool isFavorite}) async {}

  @override
  Future<void> pushHideContinue({required String workKey, int seasonNumber = 0, int episodeNumber = 0}) async {}

  @override
  Future<void> putCloudKv({
    required String scope,
    required String namespace,
    required String key,
    required Map<String, dynamic> value,
    String? workKey,
  }) async {
    if (shouldThrow) throw const SocketException('offline');
    puts.add((scope: scope, namespace: namespace, key: key, value: value, workKey: workKey));
  }

  @override
  Future<void> deleteCloudKv({required String scope, required String namespace, required String key}) async {
    if (shouldThrow) throw const SocketException('offline');
    deletes.add((scope: scope, namespace: namespace, key: key));
  }
}

void main() {
  late AppDatabase db;
  late _RecordingKvBridge bridge;
  late SyncConfigStore store;

  final speedSpec = SyncConfigSpec<double>(
    scope: SyncConfigScope.account,
    namespace: SyncConfigNamespaces.workSpeed,
    encode: (v) => {'speed': v},
    decode: (m) => (m['speed'] as num).toDouble(),
    isValid: (v) => v >= 0.25 && v <= 8.0,
  );

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    bridge = _RecordingKvBridge();
    store = SyncConfigStore(db, cloudBridge: bridge);
  });

  tearDown(() async {
    store.dispose();
    await db.close();
  });

  test('typed read/write/delete, listRawByNamespace, and change stream', () async {
    final events = <SyncConfigChange>[];
    final sub = store.changes.listen(events.add);
    addTearDown(sub.cancel);

    await store.write(speedSpec, 'tmdb:show:100', 1.5, workKey: 'tmdb:show:100');
    await Future<void>.delayed(Duration.zero);

    expect(await store.read(speedSpec, 'tmdb:show:100'), 1.5);
    expect(bridge.puts.length, 1);
    expect(bridge.puts.single.scope, 'account');
    expect(bridge.puts.single.namespace, 'work.speed');
    expect(bridge.puts.single.workKey, 'tmdb:show:100');
    expect(events.single.fromRemote, isFalse);
    expect(events.single.deleted, isFalse);

    final listed = await store.listRawByNamespace(SyncConfigScope.account, SyncConfigNamespaces.workSpeed);
    expect(listed['tmdb:show:100']?['speed'], 1.5);

    expect(() => store.write(speedSpec, 'tmdb:show:100', 99.0), throwsArgumentError);

    await store.delete(
      scope: SyncConfigScope.account,
      namespace: SyncConfigNamespaces.workSpeed,
      itemKey: 'tmdb:show:100',
    );
    await Future<void>.delayed(Duration.zero);
    expect(await store.read(speedSpec, 'tmdb:show:100'), isNull);
    expect(bridge.deletes.single.key, 'tmdb:show:100');
    expect(events.last.deleted, isTrue);
    expect(events.last.fromRemote, isFalse);
  });

  test('initial pull preserves an offline edit and a pending delete until acknowledgement', () async {
    await db.customStatement("INSERT INTO member_sync_active VALUES(1,'alice')");
    const key = 'tmdb:show:1';
    final remote = {
      'scope': 'account',
      'namespace': speedSpec.namespace,
      'item_key': key,
      'value': {'speed': 1.0},
    };
    await store.write(speedSpec, key, 2.0);
    expect(await store.applyRemoteEntry(remote), isFalse);
    expect(await store.applyRemoteEntry({...remote, 'deleted': true}), isFalse);
    expect(await store.read(speedSpec, key), 2.0);
    await store.delete(scope: speedSpec.scope, namespace: speedSpec.namespace, itemKey: key);
    expect(await store.applyRemoteEntry(remote), isFalse);
    expect(await store.read(speedSpec, key), isNull);
    await db.customStatement("DELETE FROM member_sync_outbox WHERE scope='alice' AND kind='kv'");
    expect(await store.applyRemoteEntry(remote), isTrue);
    expect(await store.read(speedSpec, key), 1.0);
  });

  test('syncToCloud: false and cloud errors preserve local persistence', () async {
    await store.write(speedSpec, 'tmdb:movie:1', 1.25, syncToCloud: false);
    expect(bridge.puts, isEmpty);

    bridge.shouldThrow = true;
    await store.write(speedSpec, 'tmdb:movie:2', 2.0);
    expect(await store.read(speedSpec, 'tmdb:movie:2'), 2.0);

    await store.delete(
      scope: SyncConfigScope.account,
      namespace: SyncConfigNamespaces.workSpeed,
      itemKey: 'tmdb:movie:2',
    );
    expect(await store.read(speedSpec, 'tmdb:movie:2'), isNull);
  });

  test('applyRemoteEntry, applyRemoteDelete, and clearAllLocalKv do not push upstream', () async {
    final remoteEvents = <SyncConfigChange>[];
    final sub = store.changes.listen(remoteEvents.add);
    addTearDown(sub.cancel);

    final applied = await store.applyRemoteEntry({
      'scope': 'account',
      'namespace': 'work.speed',
      'item_key': 'tmdb:show:77',
      'work_key': 'tmdb:show:77',
      'value': {'speed': 1.75},
      'updated_at': 1700000000000,
    });
    await Future<void>.delayed(Duration.zero);
    expect(applied, isTrue);
    expect(await store.read(speedSpec, 'tmdb:show:77'), 1.75);
    expect(remoteEvents.single.fromRemote, isTrue);
    expect(bridge.puts, isEmpty);

    final deletedViaEntry = await store.applyRemoteEntry({
      'scope': 'account',
      'namespace': 'work.speed',
      'item_key': 'tmdb:show:77',
      'deleted': true,
    });
    expect(deletedViaEntry, isTrue);
    expect(await store.read(speedSpec, 'tmdb:show:77'), isNull);

    await store.applyRemoteEntry({
      'scope': 'account',
      'namespace': 'work.skip',
      'item_key': 'tmdb:movie:5',
      'value': {'introEnabled': true, 'introStartMs': 0, 'introEndMs': 50000},
    });
    expect(await store.clearAllLocalKv(), 1);
    expect(await store.listRawByNamespace(SyncConfigScope.account, SyncConfigNamespaces.workSkip), isEmpty);
    expect(bridge.puts, isEmpty);
    expect(bridge.deletes, isEmpty);
  });

  test('applyRemoteEntry deduplicates unchanged payloads and ignores deletes for absent keys', () async {
    final events = <SyncConfigChange>[];
    final sub = store.changes.listen(events.add);
    addTearDown(sub.cancel);

    final entry = {
      'scope': 'account',
      'namespace': 'work.speed',
      'item_key': 'tmdb:movie:99',
      'work_key': 'tmdb:movie:99',
      'value': {'speed': 1.5},
      'updated_at': 1700000000000,
    };
    expect(await store.applyRemoteEntry(entry), isTrue);
    expect(await store.applyRemoteEntry({...entry, 'updated_at': 1700000005000}), isFalse);
    expect(
      await store.applyRemoteDelete(
        scope: SyncConfigScope.account,
        namespace: 'work.speed',
        itemKey: 'tmdb:movie:missing',
      ),
      isFalse,
    );
    await Future<void>.delayed(Duration.zero);
    expect(events, hasLength(1));
  });
}
