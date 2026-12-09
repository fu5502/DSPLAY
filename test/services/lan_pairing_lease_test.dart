import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/database/app_database.dart';
import 'package:dsplay/providers/companion_remote_provider.dart';
import 'package:dsplay/services/companion_remote/companion_remote_peer_service.dart';
import 'package:dsplay/services/companion_remote/lan_discovery_service.dart';
import 'package:dsplay/services/companion_remote/lan_identity_store.dart';
import 'package:dsplay/services/companion_remote/lan_pairing_service.dart';
import 'package:dsplay/services/credential_vault.dart';
import 'package:dsplay/services/companion_remote/remote_auth_context.dart';

import '../test_helpers/prefs.dart';

class _FakeLanDiscoveryService extends LanDiscoveryService {
  int startListeningCount = 0;
  int stopListeningCount = 0;
  bool _listening = false;

  @override
  bool get isListening => _listening;

  @override
  Stream<List<DiscoveredHost>> startListeningForContexts(List<RemoteAuthContext> contexts) {
    startListeningCount++;
    _listening = true;
    return const Stream<List<DiscoveredHost>>.empty();
  }

  @override
  void stopListening() {
    if (_listening) {
      stopListeningCount++;
    }
    _listening = false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
  });

  test('LanPairingService starts on first lease and stops only after last lease is released', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final lan = LanPairingService(identityStore: LanIdentityStore(db), enableUdpBroadcast: false);
    addTearDown(() async {
      await lan.stop();
      lan.dispose();
      await db.close();
    });

    final leaseA = Object();
    final leaseB = Object();

    expect(lan.isRunning, isFalse);

    await lan.acquireLease(leaseA, bindHttpPort: 0);
    expect(lan.isRunning, isTrue);
    final port = lan.listeningPort;
    expect(port, isNotNull);

    await lan.acquireLease(leaseB, bindHttpPort: 0);
    expect(lan.isRunning, isTrue);
    expect(lan.listeningPort, port);

    await lan.releaseLease(leaseA);
    expect(lan.isRunning, isTrue);

    await lan.releaseLease(leaseB);
    expect(lan.isRunning, isFalse);
    expect(lan.listeningPort, isNull);
  });

  test('LanPairingService rapid acquire immediately followed by release does not leak an open server', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final lan = LanPairingService(identityStore: LanIdentityStore(db), enableUdpBroadcast: false);
    addTearDown(() async {
      await lan.stop();
      lan.dispose();
      await db.close();
    });

    final lease = Object();
    final f1 = lan.acquireLease(lease, bindHttpPort: 0);
    final f2 = lan.releaseLease(lease);
    await Future.wait([f1, f2]);

    expect(lan.isRunning, isFalse);
    expect(lan.listeningPort, isNull);
  });

  test('LanPairingService debugSeedStateForTesting is unaffected by acquireLease and releaseLease', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final lan = LanPairingService(identityStore: LanIdentityStore(db), enableUdpBroadcast: false);
    addTearDown(() async {
      await lan.stop();
      lan.dispose();
      await db.close();
    });

    lan.debugSeedStateForTesting(deviceName: 'Seeded-Device', publicKeyBase64: 'pub');
    expect(lan.isRunning, isTrue);

    final lease = Object();
    await lan.acquireLease(lease, bindHttpPort: 0);
    expect(lan.isRunning, isTrue);
    expect(lan.listeningPort, isNull);
    expect(lan.deviceName, 'Seeded-Device');

    await lan.releaseLease(lease);
    expect(lan.isRunning, isTrue);
    expect(lan.deviceName, 'Seeded-Device');
  });

  test('CompanionRemoteProvider passive discovery leases start and stop without latching on refresh', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final lan = LanPairingService(identityStore: LanIdentityStore(db), enableUdpBroadcast: false);
    final discovery = _FakeLanDiscoveryService();
    final provider = CompanionRemoteProvider.forTesting(
      peerServiceFactory: CompanionRemotePeerService.new,
      discoveryServiceFactory: () => discovery,
    );
    addTearDown(() async {
      provider.dispose();
      await lan.stop();
      lan.dispose();
      await db.close();
    });

    lan.debugSeedStateForTesting(
      deviceId: 'my-device',
      deviceName: 'My PC',
      publicKeyBase64: 'my-pub',
      trusted: [
        const LanTrustedPeer(
          deviceId: 'tv-1',
          deviceName: 'Living Room TV',
          pubKeyBase64: 'tv-pub',
          sharedKeyBase64: 'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA=',
          pairedAtMs: 1000,
        ),
      ],
    );
    expect(await provider.ensureLanCryptoReady(lan), isTrue);
    expect(discovery.isListening, isFalse);

    final lease = Object();
    provider.acquirePassiveDiscoveryLease(lease);
    expect(discovery.isListening, isTrue);
    expect(discovery.startListeningCount, 1);

    await provider.refreshOnlineDeviceStatuses();
    expect(discovery.isListening, isTrue);

    provider.releasePassiveDiscoveryLease(lease);
    expect(discovery.isListening, isFalse);
    expect(discovery.stopListeningCount, 1);

    // Calling refreshOnlineDeviceStatuses with no active lease does not latch discovery back on.
    await provider.refreshOnlineDeviceStatuses();
    expect(discovery.isListening, isFalse);
  });
}
