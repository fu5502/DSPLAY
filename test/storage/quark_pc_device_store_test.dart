import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/storage/drivers/quark_pc_device_store.dart';
import 'package:dsplay/storage/drivers/quark_pc_session.dart';
import 'package:dsplay/storage/storage_driver.dart';
import 'package:dsplay/utils/device_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late SharedPreferencesAsyncPlatform? previousAsyncPlatform;
  late InMemorySharedPreferencesAsync asyncStore;
  late SharedPreferencesWithCache prefs;
  late Uint8List systemId;
  late int systemIdReads;

  setUp(() async {
    previousAsyncPlatform = SharedPreferencesAsyncPlatform.instance;
    asyncStore = InMemorySharedPreferencesAsync.empty();
    SharedPreferencesAsyncPlatform.instance = asyncStore;
    prefs = await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions());
    QuarkPcDeviceStore.resetForTest();
    systemId = Uint8List.fromList(List.generate(32, (i) => i));
    systemIdReads = 0;
    messenger.setMockMethodCallHandler(deviceChannel, (call) async {
      expect(call.method, 'getPublisherSystemId');
      systemIdReads++;
      return systemId;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(deviceChannel, null);
    QuarkPcDeviceStore.resetForTest();
    SharedPreferencesAsyncPlatform.instance = previousAsyncPlatform;
  });

  group('QuarkPcDeviceStore', () {
    Future<QuarkPcDevice> freshInstall() async {
      QuarkPcDeviceStore.resetForTest();
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final empty = await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions());
      return QuarkPcDeviceStore.getOrCreate(prefs: empty);
    }

    test('fresh Windows stores derive the same identity on one system and distinct identities on two', () async {
      final original = await freshInstall();
      expect(original.utdid, '+1pUNjWMhigDAB9r7ZpXb/B2');
      expect(original.machine, 'DESKTOP-8C065F');
      expect((await freshInstall()).toJson(), original.toJson());
      systemId = Uint8List.fromList(List.generate(32, (i) => i + 1));
      final other = await freshInstall();
      expect(other.utdid, isNot(original.utdid));
      expect(other.machine, isNot(original.machine));
    }, skip: !Platform.isWindows);

    test('a stored identity wins without reading the system ID or rewriting the setting', () async {
      const old = QuarkPcDevice(utdid: 'existing-identity', machine: 'DESKTOP-123ABC');
      final value = jsonEncode(old.toJson());
      await prefs.setString(QuarkPcDeviceStore.prefsKey, value);
      expect((await QuarkPcDeviceStore.getOrCreate(prefs: prefs)).toJson(), old.toJson());
      expect(prefs.getString(QuarkPcDeviceStore.prefsKey), value);
      expect(systemIdReads, 0);
    });

    test('a failed Windows ID read leaves the store empty so login can retry', () async {
      final original = systemId;
      systemId = Uint8List(0);
      await expectLater(QuarkPcDeviceStore.getOrCreate(prefs: prefs), throwsA(isA<StorageException>()));
      expect(prefs.getString(QuarkPcDeviceStore.prefsKey), isNull);
      systemId = original;
      expect((await QuarkPcDeviceStore.getOrCreate(prefs: prefs)).machine, 'DESKTOP-8C065F');
    }, skip: !Platform.isWindows);

    test('loadIfPresent does not generate a device when storage is empty', () async {
      expect(await QuarkPcDeviceStore.loadIfPresent(prefs: prefs), isNull);
      expect(QuarkPcDeviceStore.cached, isNull);
    });

    test('getOrCreate persists a single device across simulated restarts', () async {
      final first = await QuarkPcDeviceStore.getOrCreate(prefs: prefs);
      expect(first.utdid, isNotEmpty);
      expect(first.machine, startsWith('DESKTOP-'));
      expect(QuarkPcDeviceStore.cached?.utdid, first.utdid);

      // Same in-memory run (e.g., mode switch or second mount).
      final second = await QuarkPcDeviceStore.getOrCreate(prefs: prefs);
      expect(second.utdid, first.utdid);
      expect(second.machine, first.machine);

      // Simulate cold restart with a fresh cache over the same backing store.
      QuarkPcDeviceStore.resetForTest();
      final restartedPrefs = await SharedPreferencesWithCache.create(
        cacheOptions: const SharedPreferencesWithCacheOptions(),
      );
      final loaded = await QuarkPcDeviceStore.loadIfPresent(prefs: restartedPrefs);
      expect(loaded?.utdid, first.utdid);
      expect(loaded?.machine, first.machine);

      // In-memory fast path returns cached value without needing prefs again.
      final fromMemory = await QuarkPcDeviceStore.getOrCreate();
      expect(fromMemory.utdid, first.utdid);
      expect(fromMemory.machine, first.machine);
    });

    test('adoptIfAbsent saves existing mount device when store has none and preserves first owner', () async {
      const firstMountDevice = QuarkPcDevice(utdid: 'utdid-1', machine: 'DESKTOP-AAAAAA');
      const otherMountDevice = QuarkPcDevice(utdid: 'utdid-2', machine: 'DESKTOP-BBBBBB');

      final adopted = await QuarkPcDeviceStore.adoptIfAbsent(firstMountDevice, prefs: prefs);
      expect(adopted.utdid, 'utdid-1');
      expect(adopted.machine, 'DESKTOP-AAAAAA');
      expect(systemIdReads, 0);

      final ignored = await QuarkPcDeviceStore.adoptIfAbsent(otherMountDevice, prefs: prefs);
      expect(ignored.utdid, 'utdid-1');
      expect(ignored.machine, 'DESKTOP-AAAAAA');

      // After clearing memory cache, persisted value still wins over a different seed.
      QuarkPcDeviceStore.resetForTest();
      final fromDisk = await QuarkPcDeviceStore.getOrCreate(seed: otherMountDevice, prefs: prefs);
      expect(fromDisk.utdid, 'utdid-1');
      expect(fromDisk.machine, 'DESKTOP-AAAAAA');
    });
  });
}
