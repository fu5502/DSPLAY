import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// One SMB server found on the local network.
class SmbLanDevice {
  const SmbLanDevice({required this.host, this.name});

  /// IPv4 address the server answered on.
  final String host;

  /// NetBIOS computer name, when the server announced one.
  final String? name;

  /// What a picker shows: the NetBIOS name when there is one, else the address.
  String get label {
    final value = name?.trim() ?? '';
    return value.isEmpty ? host : value;
  }
}

/// Finds SMB servers on the local network.
///
/// Two cheap probes run side by side, both confined to the machine's own
/// private IPv4 networks:
///
/// * a NetBIOS name-status broadcast (`*` on UDP 137), which is how Samba,
///   Synology DSM and Windows announce their computer name;
/// * a TCP connect to port 445 across the /24 of each private interface, which
///   finds servers that do not answer NetBIOS.
///
/// Everything is deadline-bounded and never throws: a network that blocks
/// broadcasts or scans simply yields an empty list, and the form stays usable.
class SmbLanDiscovery {
  const SmbLanDiscovery._();

  /// Port every SMB2/3 server listens on.
  static const int smbPort = 445;

  /// NetBIOS name service port.
  static const int _netbiosPort = 137;

  /// How long a single port probe may take.
  static const Duration _probeTimeout = Duration(milliseconds: 350);

  /// Upper bound on probes in flight, so a /24 scan stays polite.
  static const int _maxInFlight = 64;

  /// How long the NetBIOS broadcast waits for answers.
  static const Duration _netbiosWindow = Duration(milliseconds: 1500);

  /// Scans the local networks for SMB servers. Finishes by [timeout] at the
  /// latest and returns whatever was found, sorted by display name.
  static Future<List<SmbLanDevice>> discover({Duration timeout = const Duration(seconds: 4)}) async {
    final found = <String, SmbLanDevice>{};
    final subnets = await _privateSubnets();
    if (subnets.isEmpty) return const [];
    final deadline = DateTime.now().add(timeout);
    await Future.wait([
      _listenForNetbios(found, subnets, _netbiosWindow),
      _probePort445(found, subnets, deadline),
    ]);
    final devices = found.values.toList()
      ..sort((a, b) {
        final byName = a.label.toLowerCase().compareTo(b.label.toLowerCase());
        return byName != 0 ? byName : a.host.compareTo(b.host);
      });
    return devices;
  }

  /// Whether [host] accepts a connection on the SMB port right now.
  ///
  /// Used to confirm an address the user typed (or picked) without saving a
  /// mount first.
  static Future<bool> isSmbReachable(String host, {Duration timeout = const Duration(milliseconds: 800)}) async {
    final name = host.trim();
    if (name.isEmpty) return false;
    try {
      final socket = await Socket.connect(name, smbPort, timeout: timeout);
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The private /24 prefixes this machine sits on.
  ///
  /// Only RFC 1918 ranges count: VPN overlays (Tailscale's 100.64/10, link
  /// local) are not where a NAS lives, and scanning them would waste the
  /// deadline.
  static Future<List<String>> _privateSubnets() async {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    final subnets = <String>{};
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        final raw = address.rawAddress;
        if (raw.length != 4) continue;
        final a = raw[0], b = raw[1];
        final isPrivate = a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
        if (!isPrivate) continue;
        subnets.add('${raw[0]}.${raw[1]}.${raw[2]}');
      }
    }
    return subnets.toList();
  }

  static Future<void> _listenForNetbios(
    Map<String, SmbLanDevice> found,
    List<String> subnets,
    Duration window,
  ) async {
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    Timer? windowTimer;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      final packet = _nbstatQuery();
      final addresses = <InternetAddress>{InternetAddress('255.255.255.255')};
      for (final subnet in subnets) {
        addresses.add(InternetAddress('$subnet.255'));
      }
      for (final address in addresses) {
        try {
          socket.send(packet, address, _netbiosPort);
        } catch (_) {
          // No route on this interface; the remaining broadcasts still go out.
        }
      }
      final finished = Completer<void>();
      subscription = socket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          final datagram = socket?.receive();
          if (datagram == null) return;
          parseNbstatResponse(datagram.data, found);
        },
        onError: (Object _) {},
      );
      windowTimer = Timer(window, () {
        if (!finished.isCompleted) finished.complete();
      });
      await finished.future;
    } catch (_) {
      // Broadcast is unavailable (no permission, no interface): the port scan
      // still covers discovery.
    } finally {
      windowTimer?.cancel();
      await subscription?.cancel();
      socket?.close();
    }
  }

  /// A NetBIOS name-status query for the wildcard name `*`.
  ///
  /// The 16-byte name is `*` plus fifteen spaces, then first-level encoded
  /// (each byte as two letters). QTYPE is NBSTAT (0x21).
  static Uint8List _nbstatQuery() {
    final name = StringBuffer('CK');
    for (var i = 0; i < 15; i++) {
      name.write('CA');
    }
    return Uint8List.fromList([
      0x20, 0x25, // transaction id
      0x00, 0x00, // flags: query
      0x00, 0x01, // questions: 1
      0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // answers / authority / additional
      0x20, ...name.toString().codeUnits,
      0x00, // end of name
      0x00, 0x21, // NBSTAT
      0x00, 0x01, // IN
    ]);
  }

  /// Reads a NetBIOS name-status response and records the computer name and
  /// every address it advertises. Malformed or unrelated packets are ignored.
  ///
  /// Public so the packet layout can be pinned by a test without a network.
  static void parseNbstatResponse(Uint8List data, Map<String, SmbLanDevice> found) {
    if (data.length < 12) return;
    final questions = (data[4] << 8) | data[5];
    final answers = (data[6] << 8) | data[7];
    var at = 12;
    for (var i = 0; i < questions && at < data.length; i++) {
      at = _skipName(data, at) + 4;
    }
    for (var i = 0; i < answers && at + 10 <= data.length; i++) {
      at = _skipName(data, at);
      if (at + 10 > data.length) return;
      final type = (data[at] << 8) | data[at + 1];
      at += 2;
      at += 2; // class
      at += 4; // ttl
      final length = (data[at] << 8) | data[at + 1];
      at += 2;
      final end = at + length;
      if (end > data.length) return;
      if (type == 0x0020 && at < data.length) {
        _readNbstatRecord(data, at, end, found);
      }
      at = end;
    }
  }

  static void _readNbstatRecord(Uint8List data, int at, int end, Map<String, SmbLanDevice> found) {
    final count = data[at];
    var cursor = at + 1;
    String? name;
    for (var i = 0; i < count && cursor + 18 <= end; i++) {
      final raw = Uint8List.sublistView(data, cursor, cursor + 16);
      final flags = (data[cursor + 16] << 8) | data[cursor + 17];
      cursor += 18;
      final isGroup = flags & 0x8000 != 0;
      final text = String.fromCharCodes(raw).replaceAll(RegExp(r'\s+$'), '');
      if (!isGroup && name == null && text.isNotEmpty) name = text;
    }
    // Skip the six-byte adapter address; what follows are IPv4 addresses.
    cursor += 6;
    while (cursor + 4 <= end) {
      final ip = '${data[cursor]}.${data[cursor + 1]}.${data[cursor + 2]}.${data[cursor + 3]}';
      if (ip != '0.0.0.0') {
        final existing = found[ip];
        if (existing == null) {
          found[ip] = SmbLanDevice(host: ip, name: name);
        } else if (existing.name == null && name != null) {
          found[ip] = SmbLanDevice(host: ip, name: name);
        }
      }
      cursor += 4;
    }
  }

  /// Skips a (possibly compressed) DNS-style name.
  static int _skipName(Uint8List data, int at) {
    while (at < data.length) {
      final length = data[at];
      if (length == 0) return at + 1;
      if (length & 0xC0 == 0xC0) return at + 2;
      at += 1 + length;
    }
    return at;
  }

  static Future<void> _probePort445(
    Map<String, SmbLanDevice> found,
    List<String> subnets,
    DateTime deadline,
  ) async {
    final targets = <String>[];
    for (final subnet in subnets) {
      for (var host = 1; host <= 254; host++) {
        final ip = '$subnet.$host';
        if (!found.containsKey(ip)) targets.add(ip);
      }
    }
    var next = 0;
    Future<void> worker() async {
      while (true) {
        if (DateTime.now().isAfter(deadline)) return;
        final index = next++;
        if (index >= targets.length) return;
        final ip = targets[index];
        try {
          final socket = await Socket.connect(ip, smbPort, timeout: _probeTimeout);
          socket.destroy();
          found.putIfAbsent(ip, () => SmbLanDevice(host: ip));
        } catch (_) {
          // Not an SMB server, or no answer in time.
        }
      }
    }

    final workers = math.min(_maxInFlight, math.max(1, targets.length));
    await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  }
}
