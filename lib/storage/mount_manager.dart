import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../services/connectivity_probe.dart';
import '../utils/app_logger.dart';
import 'drivers/local_storage_driver.dart';
import 'drivers/oauth_drive_grant.dart';
import 'drivers/quark_pc_device_store.dart';
import 'drivers/quark_pc_session.dart';
import 'drivers/quark_storage_driver.dart';
import 'drivers/smb_storage_driver.dart';
import 'drivers/webdav_storage_driver.dart';
import 'http_range_reader.dart';
import '../library_cloud/cloud_api_client.dart';
import 'drivers/oauth_drive_driver.dart';
import 'mount_registry.dart';
import 'storage_driver.dart';
import 'storage_mount.dart';
import 'stream_proxy.dart';
import 'stream_variant.dart';

enum MountOnlineStatus {
  unknown,
  probing,
  onlinePrimary,
  onlineFallback,
  authExpired,
  offline,
  probeFailed;

  bool get isFailure => this == authExpired || this == offline || this == probeFailed;
}

typedef MountDriverFactory = StorageDriver Function(StorageMount mount, {bool useFallback});

/// Owns the live [StorageDriver] of every mount and the [StreamProxy] that
/// serves their files. The scanner, the player and the downloader all reach
/// storage through here so each mount has exactly one driver instance — and
/// therefore one request throttle and one link cache.
class MountManager {
  MountManager(
    this.registry, {
    StreamProxy? proxy,
    BulkReadOptions Function()? bulkOptions,
    this._driverFactory,
    this.driveSession,
    this.onCredentialsRotated,
    this.syncCredentials,
    this.driveHttpClientFactory,
  }) : proxy = proxy ?? StreamProxy(bulkOptions: bulkOptions);

  final CloudApiClient? Function()? driveSession;
  final VoidCallback? onCredentialsRotated;
  final Future<void> Function()? syncCredentials;
  final http.Client Function()? driveHttpClientFactory;
  final MountRegistry registry;
  final StreamProxy proxy;
  final MountDriverFactory? _driverFactory;

  static const Duration quarkProbeTtl = Duration(minutes: 5);

  final Map<String, StorageDriver> _drivers = {};
  final Map<String, int> _activeEndpointIndex = {};
  final Map<String, int> _probedEndpointIndex = {};
  final Map<String, DateTime> _lastQuarkOnlineAt = {};
  final Map<String, Future<MountOnlineStatus>> _inFlightProbes = {};
  final Map<String, int> _mountGenerations = {};
  final ValueNotifier<Map<String, MountOnlineStatus>> onlineStatuses = ValueNotifier(const {});
  final ValueNotifier<Map<String, DriveAccountSnapshot>> accountSnapshots = ValueNotifier(const {});

  DriveAccountSnapshot? accountSnapshotOf(String mountId) => accountSnapshots.value[mountId];

  void _setAccountSnapshot(String mountId, DriveAccountSnapshot snapshot) {
    if (_disposed) return;
    accountSnapshots.value = {...accountSnapshots.value, mountId: snapshot};
  }

  void _removeAccountSnapshot(String mountId) {
    if (_disposed || !accountSnapshots.value.containsKey(mountId)) return;
    final next = Map<String, DriveAccountSnapshot>.from(accountSnapshots.value)..remove(mountId);
    accountSnapshots.value = next;
  }

  /// Records a freshly probed [snapshot] for [mountId] and seeds its live driver.
  void recordAccountSnapshot(String mountId, DriveAccountSnapshot snapshot) {
    if (_disposed) return;
    _setAccountSnapshot(mountId, snapshot);
    if (_drivers[mountId] case final AccountProbeSource liveProbe) {
      liveProbe.seedAccountSnapshot(snapshot);
    }
  }

  int _generationOf(String mountId) => _mountGenerations[mountId] ?? 0;

  void _bumpMountGeneration(String mountId) {
    _mountGenerations[mountId] = _generationOf(mountId) + 1;
    _inFlightProbes.remove(mountId);
    _probedEndpointIndex.remove(mountId);
  }

  bool _showOfflineMounts = true;
  bool _monitoring = false;
  bool _disposed = false;
  StreamSubscription<Object?>? _connectivitySub;
  Future<void>? _activeProbeAll;
  Completer<void>? _queuedProbeAll;
  bool _reprobeForce = false;

  VoidCallback? onReachabilityChanged;

  bool get showOfflineMounts => _showOfflineMounts;

  void setShowOfflineMounts(bool value) {
    if (_showOfflineMounts == value) return;
    _showOfflineMounts = value;
    onReachabilityChanged?.call();
  }

  MountOnlineStatus statusOf(String mountId) => onlineStatuses.value[mountId] ?? MountOnlineStatus.unknown;

  bool isMountOnline(String mountId) {
    final status = statusOf(mountId);
    return status != MountOnlineStatus.offline && status != MountOnlineStatus.authExpired;
  }

  bool isMountVerifiedOnline(String mountId) {
    final status = statusOf(mountId);
    return status == MountOnlineStatus.onlinePrimary || status == MountOnlineStatus.onlineFallback;
  }

  Set<String> get offlineMountIds => {
    for (final entry in onlineStatuses.value.entries)
      if (entry.value == MountOnlineStatus.offline || entry.value == MountOnlineStatus.authExpired) entry.key,
  };

  Set<String> get hiddenOfflineMountIds => _showOfflineMounts ? const {} : offlineMountIds;

  void setStatus(String mountId, MountOnlineStatus status, {StorageKind? kind}) {
    if (_disposed) return;
    if (status.isFailure) {
      _lastQuarkOnlineAt.remove(mountId);
    }
    if (statusOf(mountId) == status) return;
    onlineStatuses.value = {...onlineStatuses.value, mountId: status};
  }

  void seedStatusIfAbsent(String mountId, MountOnlineStatus status) {
    if (_disposed || onlineStatuses.value.containsKey(mountId)) return;
    onlineStatuses.value = {...onlineStatuses.value, mountId: status};
  }

  /// Applies a freshly probed [status] for [mountId], dropping any cached
  /// driver if the active primary/fallback route changed so the next operation
  /// builds a driver for the winning endpoint while retaining [status].
  Future<void> applyProbeStatus(
    String mountId,
    MountOnlineStatus status, {
    StorageKind? kind,
    int? endpointIndex,
  }) async {
    if (_disposed) return;
    final prev = statusOf(mountId);
    final previousEndpoint = _activeEndpointIndex[mountId] ?? (prev == MountOnlineStatus.onlineFallback ? 1 : 0);
    if (status == MountOnlineStatus.onlinePrimary) {
      _activeEndpointIndex[mountId] = endpointIndex ?? 0;
    } else if (status == MountOnlineStatus.onlineFallback) {
      _activeEndpointIndex[mountId] =
          endpointIndex ?? _probedEndpointIndex[mountId] ?? _activeEndpointIndex[mountId] ?? 1;
    } else {
      _activeEndpointIndex.remove(mountId);
    }
    final nextEndpoint = _activeEndpointIndex[mountId] ?? 0;
    final endpointChanged = previousEndpoint != nextEndpoint;
    final switchedToOrFromFallback =
        (prev != status) && (status == MountOnlineStatus.onlineFallback || prev == MountOnlineStatus.onlineFallback);
    if (endpointChanged || switchedToOrFromFallback) {
      await _dropDriver(mountId);
    }
    if (status == MountOnlineStatus.onlinePrimary && kind == StorageKind.quark) {
      _lastQuarkOnlineAt[mountId] = clock.now();
    } else if (status.isFailure) {
      _lastQuarkOnlineAt.remove(mountId);
    }
    final prevHidden = Set<String>.from(hiddenOfflineMountIds);
    if (prev != status) {
      onlineStatuses.value = {...onlineStatuses.value, mountId: status};
    }
    final nextHidden = hiddenOfflineMountIds;
    if (endpointChanged || switchedToOrFromFallback || !setEquals(prevHidden, nextHidden)) {
      onReachabilityChanged?.call();
    }
  }

  /// Builds a driver for [mount] without registering it — for validating a
  /// mount the user is still editing. The caller closes it.
  StorageDriver createDriver(StorageMount mount, {bool? useFallback, int? endpointIndex}) {
    final fallbacks = mount.fallbackAddresses;
    final defaultIndex =
        _activeEndpointIndex[mount.id] ?? (statusOf(mount.id) == MountOnlineStatus.onlineFallback ? 1 : 0);
    final requestedIndex =
        endpointIndex ??
        switch (useFallback) {
          true => 1,
          false => 0,
          null => defaultIndex,
        };
    final selectedIndex = requestedIndex.clamp(0, fallbacks.length);
    final effectiveFallback = selectedIndex > 0;
    final routedMount = effectiveFallback
        ? mount.copyWith(config: {...mount.config, MountKeys.fallbackUrl: fallbacks[selectedIndex - 1]})
        : mount;
    final StorageDriver driver;
    if (_driverFactory != null) {
      driver = _driverFactory(routedMount, useFallback: effectiveFallback);
    } else {
      driver = switch (mount.kind) {
        StorageKind.oauthDrive => OAuthDriveDriver(
          routedMount,
          driveSession ?? () => null,
          proxy,
          httpClient: driveHttpClientFactory?.call(),
          onGrantRotated: mount.id.isEmpty ? null : (grant) => _persistOAuthGrant(mount.id, grant),
          syncLatestGrant: mount.id.isEmpty ? null : () => _syncLatestOAuthGrant(mount.id),
          onAuthExpired: mount.id.isEmpty ? null : () => unawaited(_markAuthExpired(mount.id, mount.kind)),
        ),
        StorageKind.local => LocalStorageDriver.fromMount(routedMount),
        StorageKind.webdav => WebDavStorageDriver.fromMount(routedMount, useFallback: effectiveFallback),
        StorageKind.quark => QuarkStorageDriver.fromMount(
          routedMount,
          fallbackDevice: _pcFallbackDevice(mount),
          onCookieChanged: (cookie) => unawaited(_persistSecret(mount.id, MountKeys.secretCookie, cookie)),
        ),
        StorageKind.smb => SmbStorageDriver.fromMount(routedMount, useFallback: effectiveFallback),
      };
    }
    final snapshot = accountSnapshotOf(mount.id);
    if (snapshot != null) {
      if (driver case final AccountProbeSource probeSource) {
        probeSource.seedAccountSnapshot(snapshot);
      }
    }
    return driver;
  }

  QuarkPcDevice? _pcFallbackDevice(StorageMount mount) {
    if (QuarkMode.parse(mount.configString(MountKeys.quarkMode)) != QuarkMode.pc) return null;
    final cached = QuarkPcDeviceStore.cached;
    if (cached != null) return cached;
    final secret = mount.secret(MountKeys.secretCookie);
    if (secret == null || secret.trim().isEmpty) return null;
    final candidate = QuarkPcSession.tryParseDevice(secret) ?? QuarkPcDevice.generate();
    unawaited(QuarkPcDeviceStore.adoptIfAbsent(candidate));
    return QuarkPcDeviceStore.cached ?? candidate;
  }

  /// The shared driver for [mount], created on first use.
  StorageDriver driverFor(StorageMount mount) => _drivers[mount.id] ??= createDriver(mount);

  /// A loopback URL players can open for [entry]. A [bulk] URL is for
  /// downloading the whole file and may be read over several connections.
  Future<Uri> streamUrl(StorageMount mount, StorageEntry entry, {bool bulk = false}) {
    return proxy.register(mountId: mount.id, driver: driverFor(mount), entry: entry, bulk: bulk);
  }

  /// The transcoded renditions [mount]'s backend offers for [entry], best
  /// first. Empty for backends that transcode nothing.
  Future<List<StreamVariant>> streamVariants(StorageMount mount, StorageEntry entry) async {
    return switch (driverFor(mount)) {
      final StreamVariantSource source => source.streamVariants(entry),
      _ => const [],
    };
  }

  /// The rendition names [mount]'s backend uses, best first.
  List<String> variantOrder(StorageMount mount) {
    return switch (driverFor(mount)) {
      final StreamVariantSource source => source.variantOrder,
      _ => const [],
    };
  }

  /// A loopback URL players can open for the [variant] rendition of [entry].
  Future<Uri> variantUrl(StorageMount mount, StorageEntry entry, StreamVariant variant) {
    final driver = driverFor(mount);
    if (driver is! StreamVariantSource) {
      throw const StorageException(StorageErrorKind.unsupported, 'This storage offers no renditions');
    }
    return proxy.registerVariant(
      mountId: mount.id,
      source: driver as StreamVariantSource,
      entry: entry,
      variant: variant,
    );
  }

  /// Saves [mount] and discards its current driver so the next use picks up
  /// the new settings.
  Future<void> save(StorageMount mount) async {
    _bumpMountGeneration(mount.id);
    _removeAccountSnapshot(mount.id);
    _lastQuarkOnlineAt.remove(mount.id);
    _activeEndpointIndex.remove(mount.id);
    await registry.saveUserEdit(mount);
    await _dropDriver(mount.id);
  }

  /// Updates Quark mount options in place so existing transfers and the live
  /// driver keep running uninterrupted.
  Future<void> saveQuarkOptions(String mountId, {required bool autoIncrementalScan}) async {
    final updated = await registry.updateQuarkOptions(mountId, autoIncrementalScan: autoIncrementalScan);
    if (!updated) throw const StorageException(StorageErrorKind.notFound, 'Quark mount no longer exists');
  }

  Future<void> remove(String mountId) async {
    _bumpMountGeneration(mountId);
    _lastQuarkOnlineAt.remove(mountId);
    _removeAccountSnapshot(mountId);
    _activeEndpointIndex.remove(mountId);
    await registry.remove(mountId);
    await _dropDriver(mountId);
    if (!_disposed && onlineStatuses.value.containsKey(mountId)) {
      final updated = Map<String, MountOnlineStatus>.from(onlineStatuses.value)..remove(mountId);
      onlineStatuses.value = updated;
    }
  }

  /// Forces an OAuth token refresh for [mountId], persists the rotated grant,
  /// and re-probes reachability and account metadata.
  Future<OAuthDriveGrant> refreshOAuthToken(String mountId) async {
    final mount = await registry.get(mountId);
    if (mount == null) {
      throw const StorageException(StorageErrorKind.notFound, '网盘挂载不存在');
    }
    if (mount.kind != StorageKind.oauthDrive) {
      throw const StorageException(StorageErrorKind.unsupported, '该挂载不支持 OAuth 令牌刷新');
    }
    final driver = driverFor(mount);
    if (driver is! OAuthDriveDriver) {
      throw const StorageException(StorageErrorKind.unsupported, '该挂载驱动不支持令牌刷新');
    }
    final OAuthDriveGrant refreshed;
    try {
      refreshed = await driver.refreshToken();
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) {
        await _markAuthExpired(mountId, mount.kind);
      }
      rethrow;
    }
    _bumpMountGeneration(mountId);
    _removeAccountSnapshot(mountId);
    final latestMount = await registry.get(mountId) ?? mount;
    final probed = await probeMount(latestMount, timeout: const Duration(seconds: 10));
    await applyProbeStatus(mountId, probed, kind: latestMount.kind);
    return refreshed;
  }

  /// Probes whether [mount] (and any configured fallback URL/host) is reachable
  /// at the storage protocol level within [timeout]. Concurrent calls for the
  /// same mount share the in-flight probe unless its configuration generation
  /// changes mid-flight.
  Future<MountOnlineStatus> probeMount(StorageMount mount, {Duration timeout = const Duration(milliseconds: 2000)}) {
    final existing = _inFlightProbes[mount.id];
    if (existing != null) return existing;
    final generation = _generationOf(mount.id);
    late final Future<MountOnlineStatus> job;
    job = _probeMountOnce(mount, timeout: timeout, generation: generation).whenComplete(() {
      if (identical(_inFlightProbes[mount.id], job)) {
        _inFlightProbes.remove(mount.id);
      }
    });
    _inFlightProbes[mount.id] = job;
    return job;
  }

  Future<MountOnlineStatus> _probeMountOnce(
    StorageMount mount, {
    required Duration timeout,
    required int generation,
  }) async {
    switch (mount.kind) {
      case StorageKind.local:
        StorageDriver? driver;
        try {
          driver = createDriver(mount, useFallback: false);
          await driver.check().timeout(timeout);
          return MountOnlineStatus.onlinePrimary;
        } catch (_) {
          return MountOnlineStatus.offline;
        } finally {
          await driver?.close();
        }
      case StorageKind.oauthDrive:
      case StorageKind.quark:
        StorageDriver? driver;
        bool isCurrent() => !_disposed && _generationOf(mount.id) == generation;
        try {
          driver = createDriver(mount, useFallback: false);
          if (driver case final AccountProbeSource accountProbe) {
            final snapshot = await accountProbe.probeAccount().timeout(timeout);
            if (isCurrent()) {
              _setAccountSnapshot(mount.id, snapshot);
              _lastQuarkOnlineAt[mount.id] = clock.now();
              if (_drivers[mount.id] case final AccountProbeSource liveProbe) {
                liveProbe.seedAccountSnapshot(snapshot);
              }
              appLogger.d(
                'Account probe ok: mount=${mount.id} kind=${mount.kind.name} tier=${snapshot.memberTier ?? 'unknown'}',
              );
            }
          } else {
            await driver.check().timeout(timeout);
            if (isCurrent()) {
              _lastQuarkOnlineAt[mount.id] = clock.now();
            }
          }
          return MountOnlineStatus.onlinePrimary;
        } catch (error) {
          final status = switch (error) {
            StorageException(kind: StorageErrorKind.unauthorized) => MountOnlineStatus.authExpired,
            StorageException(kind: StorageErrorKind.network) ||
            TimeoutException() ||
            SocketException() => MountOnlineStatus.offline,
            _ => MountOnlineStatus.probeFailed,
          };
          if (isCurrent()) {
            _lastQuarkOnlineAt.remove(mount.id);
            if (status == MountOnlineStatus.authExpired) {
              _removeAccountSnapshot(mount.id);
              appLogger.w('Mount credentials expired: mount=${mount.id} kind=${mount.kind.name}');
            }
          }
          return status;
        } finally {
          await driver?.close();
        }
      case StorageKind.webdav:
      case StorageKind.smb:
        var authFailed = false;
        final fallbacks = mount.fallbackAddresses;
        for (var index = 0; index <= fallbacks.length; index++) {
          final probe = await _probeEndpoint(mount, endpointIndex: index, timeout: timeout);
          if (probe.reachable && !probe.authFailed) {
            if (!_disposed && _generationOf(mount.id) == generation) _probedEndpointIndex[mount.id] = index;
            return index == 0 ? MountOnlineStatus.onlinePrimary : MountOnlineStatus.onlineFallback;
          }
          authFailed = authFailed || probe.authFailed;
        }
        if (!_disposed && _generationOf(mount.id) == generation) _probedEndpointIndex.remove(mount.id);
        return authFailed ? MountOnlineStatus.authExpired : MountOnlineStatus.offline;
    }
  }

  Future<({bool reachable, bool authFailed})> _probeEndpoint(
    StorageMount mount, {
    required int endpointIndex,
    required Duration timeout,
  }) async {
    final StorageDriver driver;
    try {
      driver = createDriver(mount, endpointIndex: endpointIndex);
    } catch (_) {
      return (reachable: false, authFailed: false);
    }
    try {
      await driver.check().timeout(timeout);
      return (reachable: true, authFailed: false);
    } on StorageException catch (e) {
      if (e.kind == StorageErrorKind.unauthorized) {
        return (reachable: true, authFailed: true);
      }
      return (reachable: false, authFailed: false);
    } catch (_) {
      return (reachable: false, authFailed: false);
    } finally {
      await driver.close();
    }
  }

  /// Concurrently probes all configured mounts, updates [onlineStatuses],
  /// drops drivers whose active primary/fallback endpoint changed, and invokes
  /// [onReachabilityChanged] when visibility or routes changed.
  Future<void> probeAll({Duration timeout = const Duration(milliseconds: 2000), bool force = false}) {
    final running = _activeProbeAll;
    if (running != null) {
      if (force) _reprobeForce = true;
      return (_queuedProbeAll ??= Completer<void>()).future;
    }
    return _startProbeAll(timeout: timeout, force: force);
  }

  Future<void> _startProbeAll({required Duration timeout, required bool force, Completer<void>? ownCompleter}) {
    late final Future<void> job;
    job = _runProbeAll(timeout: timeout, force: force).whenComplete(() {
      if (identical(_activeProbeAll, job)) _activeProbeAll = null;
      if (ownCompleter != null && !ownCompleter.isCompleted) {
        ownCompleter.complete();
      }
      final queued = _queuedProbeAll;
      if (queued != null) {
        _queuedProbeAll = null;
        final nextForce = _reprobeForce;
        _reprobeForce = false;
        if (_disposed) {
          if (!queued.isCompleted) queued.complete();
        } else {
          unawaited(_startProbeAll(timeout: timeout, force: nextForce, ownCompleter: queued));
        }
      }
    });
    _activeProbeAll = job;
    return job;
  }

  Future<void> _runProbeAll({required Duration timeout, required bool force}) async {
    if (_disposed) return;
    final totalSw = Stopwatch()..start();
    final List<StorageMount> mounts;
    try {
      mounts = await registry.list();
    } catch (e) {
      appLogger.d('MountManager.probeAll skipped: failed to list mounts ($e)');
      return;
    }
    if (_disposed) return;

    final previousHidden = Set<String>.from(hiddenOfflineMountIds);
    final previousStatuses = Map<String, MountOnlineStatus>.from(onlineStatuses.value);
    final previousRoutes = Map<String, int>.from(_activeEndpointIndex);
    final activeIds = {for (final m in mounts) m.id};

    // Only mark unprobed mounts as probing so settled offline mounts don't flicker.
    final initial = <String, MountOnlineStatus>{
      for (final mount in mounts) mount.id: previousStatuses[mount.id] ?? MountOnlineStatus.probing,
    };
    onlineStatuses.value = initial;

    final startGenerations = {for (final mount in mounts) mount.id: _generationOf(mount.id)};

    final perMountTimings = <String>[];
    final results = await Future.wait([
      for (final mount in mounts)
        () async {
          final sw = Stopwatch()..start();
          if (!force &&
              mount.kind == StorageKind.quark &&
              previousStatuses[mount.id] == MountOnlineStatus.onlinePrimary) {
            final lastAt = _lastQuarkOnlineAt[mount.id];
            if (lastAt != null && clock.now().difference(lastAt) < quarkProbeTtl) {
              if (debugLoggingEnabled) {
                perMountTimings.add(
                  '${mount.kind.name}:${sw.elapsedMilliseconds}ms(${MountOnlineStatus.onlinePrimary.name},cached)',
                );
              }
              return (mount, MountOnlineStatus.onlinePrimary, false);
            }
          }
          final status = await probeMount(mount, timeout: timeout);
          if (debugLoggingEnabled) {
            perMountTimings.add('${mount.kind.name}:${sw.elapsedMilliseconds}ms(${status.name})');
          }
          return (mount, status, true);
        }(),
    ]);
    if (_disposed) return;
    if (debugLoggingEnabled && mounts.isNotEmpty) {
      appLogger.d(
        'MountManager timing (probeAll): force=$force total=${totalSw.elapsedMilliseconds}ms '
        'mounts=${mounts.length} perMount=[${perMountTimings.join(', ')}]',
      );
    }

    var routeChanged = false;
    final nextStatuses = <String, MountOnlineStatus>{};
    final currentStatuses = onlineStatuses.value;
    for (final (mount, status, didProbe) in results) {
      final id = mount.id;
      if (_generationOf(id) != startGenerations[id]) {
        if (currentStatuses[id] case final curStatus?) {
          nextStatuses[id] = curStatus;
        }
        continue;
      }
      nextStatuses[id] = status;
      if (mount.kind == StorageKind.quark) {
        if (didProbe && status == MountOnlineStatus.onlinePrimary) {
          _lastQuarkOnlineAt[id] = clock.now();
        } else if (status.isFailure) {
          _lastQuarkOnlineAt.remove(id);
        }
      }
      final prev = previousStatuses[id];
      if (status == MountOnlineStatus.onlineFallback) {
        _activeEndpointIndex[id] = _probedEndpointIndex[id] ?? 1;
      } else {
        _activeEndpointIndex.remove(id);
      }
      final previousEndpoint = previousRoutes[id] ?? (prev == MountOnlineStatus.onlineFallback ? 1 : 0);
      final nextEndpoint = _activeEndpointIndex[id] ?? (status == MountOnlineStatus.onlineFallback ? 1 : 0);
      final switchedRoute =
          previousEndpoint != nextEndpoint ||
          (prev == MountOnlineStatus.onlinePrimary && status == MountOnlineStatus.onlineFallback) ||
          (prev == MountOnlineStatus.onlineFallback && status == MountOnlineStatus.onlinePrimary);
      if (switchedRoute) {
        routeChanged = true;
        await _dropDriver(id);
      }
    }

    // Remove deleted mounts that disappeared while probing.
    nextStatuses.removeWhere((id, _) => !activeIds.contains(id));
    _lastQuarkOnlineAt.removeWhere((id, _) => !activeIds.contains(id));
    final currentSnapshots = accountSnapshots.value;
    if (currentSnapshots.keys.any((id) => !activeIds.contains(id))) {
      accountSnapshots.value = {
        for (final entry in currentSnapshots.entries)
          if (activeIds.contains(entry.key)) entry.key: entry.value,
      };
    }
    _probedEndpointIndex.removeWhere((id, _) => !activeIds.contains(id));
    _activeEndpointIndex.removeWhere((id, _) => !activeIds.contains(id));
    _mountGenerations.removeWhere((id, _) => !activeIds.contains(id));
    onlineStatuses.value = nextStatuses;

    final nextHidden = hiddenOfflineMountIds;
    if (routeChanged || !setEquals(previousHidden, nextHidden)) {
      onReachabilityChanged?.call();
    }
  }

  /// Starts initial background probing and re-probes whenever network
  /// connectivity changes.
  void startReachabilityMonitor() {
    if (_monitoring || _disposed) return;
    _monitoring = true;
    unawaited(probeAll());
    _connectivitySub = ConnectivityProbe.changes.listen((_) {
      if (!_disposed) unawaited(probeAll());
    });
  }

  Future<void> dropCachedDriver(
    String mountId, {
    bool resetStatus = true,
    MountOnlineStatus? nextStatus,
    StorageKind? kind,
  }) async {
    _bumpMountGeneration(mountId);
    _lastQuarkOnlineAt.remove(mountId);
    _removeAccountSnapshot(mountId);
    _activeEndpointIndex.remove(mountId);
    await _dropDriver(mountId);
    if (_disposed) return;
    if (nextStatus != null) {
      onlineStatuses.value = {...onlineStatuses.value, mountId: nextStatus};
    } else if (resetStatus && onlineStatuses.value.containsKey(mountId)) {
      final updated = Map<String, MountOnlineStatus>.from(onlineStatuses.value)..remove(mountId);
      onlineStatuses.value = updated;
    }
  }

  Future<void> _dropDriver(String mountId) async {
    proxy.unregisterMount(mountId);
    await _drivers.remove(mountId)?.close();
  }

  Future<void> _persistSecret(String mountId, String key, String value) async {
    try {
      // Deliberately not `save`: the running driver already holds the new value.
      await registry.updateSecret(mountId, key, value);
    } catch (e) {
      appLogger.w('Failed to persist rotated credentials for mount $mountId: $e');
    }
  }

  Future<void> _persistOAuthGrant(String mountId, OAuthDriveGrant rotated) async {
    try {
      final raw = rotated.toJsonString();
      final mounts = await registry.list();
      final targetIds = <String>{
        mountId,
        for (final m in mounts)
          if (m.kind == StorageKind.oauthDrive &&
              m.configString(MountKeys.driveProvider) == rotated.provider &&
              m.configString(MountKeys.driveAccount) == rotated.subject)
            m.id,
      };
      for (final targetId in targetIds) {
        await registry.updateSecret(targetId, MountKeys.secretOAuthGrant, raw);
        final cached = _drivers[targetId];
        if (cached is OAuthDriveDriver) {
          cached.adoptGrant(rotated);
        }
      }
      onCredentialsRotated?.call();
    } catch (e) {
      appLogger.w('Failed to persist rotated OAuth grant for mount $mountId: $e');
    }
  }

  Future<OAuthDriveGrant?> _syncLatestOAuthGrant(String mountId) async {
    final sync = syncCredentials;
    if (sync == null || mountId.isEmpty) return null;
    try {
      await sync();
      final updated = await registry.get(mountId);
      return OAuthDriveGrant.tryParseJson(updated?.secret(MountKeys.secretOAuthGrant));
    } catch (e) {
      appLogger.w('Failed to sync latest OAuth grant for mount $mountId: $e');
      return null;
    }
  }

  Future<void> _markAuthExpired(String mountId, StorageKind kind) async {
    await Future<void>.microtask(() {});
    if (_disposed) return;
    _removeAccountSnapshot(mountId);
    await applyProbeStatus(mountId, MountOnlineStatus.authExpired, kind: kind);
  }

  Future<void> dispose() async {
    _disposed = true;
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    _inFlightProbes.clear();
    _mountGenerations.clear();
    accountSnapshots.dispose();
    onlineStatuses.dispose();
    await proxy.stop();
    final drivers = _drivers.values.toList();
    _drivers.clear();
    await Future.wait(drivers.map((d) => d.close()));
  }
}
