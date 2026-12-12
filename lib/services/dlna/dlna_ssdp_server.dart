import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../utils/app_logger.dart';
import 'dlna_xml.dart';

/// Pure-Dart SSDP (UPnP Simple Service Discovery Protocol) responder and announcer
/// for the DLNA Digital Media Renderer.
class DlnaSsdpServer {
  DlnaSsdpServer({
    required this.udn,
    required this.httpPort,
    this.serverHeader = 'Android/14 UPnP/1.0 DSplay/1.0',
    this.maxAgeSeconds = 1800,
  });

  static final InternetAddress multicastAddress = InternetAddress('239.255.255.250');
  static const int ssdpPort = 1900;

  final String udn;
  final int httpPort;
  final String serverHeader;
  final int maxAgeSeconds;

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _subscription;
  Timer? _aliveTimer;
  Timer? _startupBurstTimer;
  List<({NetworkInterface interface, InternetAddress address})> _lanInterfaces = const [];
  final int _bootId = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  bool _stopped = false;

  List<({String type, String usn})> get _targets => [
    (type: 'upnp:rootdevice', usn: 'uuid:$udn::upnp:rootdevice'),
    (type: 'uuid:$udn', usn: 'uuid:$udn'),
    (type: kDlnaMediaRendererDeviceType, usn: 'uuid:$udn::$kDlnaMediaRendererDeviceType'),
    (type: kDlnaAvTransportServiceType, usn: 'uuid:$udn::$kDlnaAvTransportServiceType'),
    (type: kDlnaRenderingControlServiceType, usn: 'uuid:$udn::$kDlnaRenderingControlServiceType'),
    (type: kDlnaConnectionManagerServiceType, usn: 'uuid:$udn::$kDlnaConnectionManagerServiceType'),
  ];

  bool get isRunning => _socket != null && !_stopped;

  Future<void> start() async {
    if (_socket != null) return;
    _stopped = false;

    final socket = await _bindSsdpSocket();
    socket.broadcastEnabled = true;
    socket.multicastHops = 4;
    try {
      socket.multicastLoopback = false;
    } catch (_) {}

    _socket = socket;
    await _refreshInterfacesAndJoinMulticast(socket);

    _subscription = socket.listen(
      _onSocketEvent,
      onError: (Object error, StackTrace stackTrace) {
        appLogger.w('DLNA SSDP socket error', error: error, stackTrace: stackTrace);
      },
    );

    _sendAliveBurst();
    _startupBurstTimer = Timer(const Duration(milliseconds: 500), () {
      if (!_stopped) _sendAliveBurst();
    });
    _aliveTimer = Timer.periodic(const Duration(seconds: 45), (_) async {
      final currentSocket = _socket;
      if (_stopped || currentSocket == null) return;
      await _refreshInterfacesAndJoinMulticast(currentSocket);
      _sendAliveBurst();
    });

    appLogger.i(
      'DLNA SSDP started on port $ssdpPort (HTTP :$httpPort, interfaces: ${_lanInterfaces.map((e) => e.address.address).join(', ')})',
    );
  }

  Future<void> stop() async {
    _stopped = true;
    _startupBurstTimer?.cancel();
    _startupBurstTimer = null;
    _aliveTimer?.cancel();
    _aliveTimer = null;

    if (_socket != null) {
      _sendByebyeBurst();
    }

    await _subscription?.cancel();
    _subscription = null;
    _socket?.close();
    _socket = null;
    _lanInterfaces = const [];
    appLogger.i('DLNA SSDP stopped');
  }

  /// Resolves the best local IPv4 address for a peer (preferring same `/24` subnet).
  String? resolveLocalIpForPeer(InternetAddress? peer) {
    final interfaces = _lanInterfaces;
    if (interfaces.isEmpty) return null;

    if (peer != null && peer.type == InternetAddressType.IPv4) {
      final peerBytes = peer.rawAddress;
      for (final entry in interfaces) {
        final localBytes = entry.address.rawAddress;
        if (localBytes[0] == peerBytes[0] && localBytes[1] == peerBytes[1] && localBytes[2] == peerBytes[2]) {
          return entry.address.address;
        }
      }
    }

    for (final entry in interfaces) {
      if (_isPrivateLanIpv4(entry.address)) return entry.address.address;
    }
    return interfaces.first.address.address;
  }

  Future<String?> refreshAndResolveLocalIpForPeer(InternetAddress? peer) async {
    if (_lanInterfaces.isEmpty) {
      _lanInterfaces = await _discoverLanInterfaces();
    }
    return resolveLocalIpForPeer(peer);
  }

  Future<RawDatagramSocket> _bindSsdpSocket() async {
    try {
      return await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        ssdpPort,
        reuseAddress: true,
        reusePort: !Platform.isWindows,
      );
    } on SocketException {
      return RawDatagramSocket.bind(InternetAddress.anyIPv4, ssdpPort, reuseAddress: true, reusePort: false);
    }
  }

  Future<void> _refreshInterfacesAndJoinMulticast(RawDatagramSocket socket) async {
    final discovered = await _discoverLanInterfaces();
    _lanInterfaces = discovered;
    for (final entry in discovered) {
      try {
        socket.joinMulticast(multicastAddress, entry.interface);
      } catch (_) {
        // Ignore duplicate-join or interface-specific errors.
      }
    }
    if (discovered.isEmpty) {
      try {
        socket.joinMulticast(multicastAddress);
      } catch (_) {}
    }
  }

  static Future<List<({NetworkInterface interface, InternetAddress address})>> _discoverLanInterfaces() async {
    final result = <({NetworkInterface interface, InternetAddress address})>[];
    try {
      final interfaces = await NetworkInterface.list(includeLoopback: false, type: InternetAddressType.IPv4);
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.isLoopback || _isLinkLocalIpv4(addr)) continue;
          result.add((interface: iface, address: addr));
        }
      }
    } catch (e) {
      appLogger.w('DLNA failed to enumerate network interfaces', error: e);
    }
    result.sort((a, b) {
      final aPrivate = _isPrivateLanIpv4(a.address) ? 0 : 1;
      final bPrivate = _isPrivateLanIpv4(b.address) ? 0 : 1;
      return aPrivate.compareTo(bPrivate);
    });
    return result;
  }

  static bool _isLinkLocalIpv4(InternetAddress addr) {
    final b = addr.rawAddress;
    return b.length == 4 && b[0] == 169 && b[1] == 254;
  }

  static bool _isPrivateLanIpv4(InternetAddress addr) {
    final b = addr.rawAddress;
    if (b.length != 4) return false;
    if (b[0] == 192 && b[1] == 168) return true;
    if (b[0] == 10) return true;
    if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
    return false;
  }

  void _onSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read || _stopped) return;
    final socket = _socket;
    if (socket == null) return;

    while (true) {
      final datagram = socket.receive();
      if (datagram == null) break;
      _handleDatagram(datagram);
    }
  }

  void _handleDatagram(Datagram datagram) {
    final message = utf8.decode(datagram.data, allowMalformed: true);
    final lines = message.split(RegExp(r'\r?\n'));
    if (lines.isEmpty) return;

    final startLine = lines.first.trim().toUpperCase();
    if (!startLine.startsWith('M-SEARCH')) return;

    String? man;
    String? st;
    for (final line in lines.skip(1)) {
      final idx = line.indexOf(':');
      if (idx <= 0) continue;
      final key = line.substring(0, idx).trim().toLowerCase();
      final value = line.substring(idx + 1).trim();
      if (key == 'man') {
        man = value.toLowerCase();
      } else if (key == 'st') {
        st = value;
      }
    }

    if (man == null || !man.contains('ssdp:discover') || st == null || st.isEmpty) {
      return;
    }

    final localIp = resolveLocalIpForPeer(datagram.address);
    if (localIp == null) return;
    final location = 'http://$localIp:$httpPort/dlna/device.xml';

    final matchingTargets = _matchSearchTargets(st);
    for (final target in matchingTargets) {
      final response = _buildSearchResponse(location: location, st: target.type, usn: target.usn);
      _sendPacket(response, datagram.address, datagram.port);
    }
  }

  List<({String type, String usn})> _matchSearchTargets(String st) {
    final trimmed = st.trim();
    if (trimmed.toLowerCase() == 'ssdp:all') return _targets;
    return _targets.where((target) => target.type.toLowerCase() == trimmed.toLowerCase()).toList();
  }

  String _buildSearchResponse({required String location, required String st, required String usn}) {
    final dateHeader = HttpDate.format(DateTime.now().toUtc());
    return 'HTTP/1.1 200 OK\r\n'
        'CACHE-CONTROL: max-age=$maxAgeSeconds\r\n'
        'DATE: $dateHeader\r\n'
        'EXT:\r\n'
        'LOCATION: $location\r\n'
        'SERVER: $serverHeader\r\n'
        'ST: $st\r\n'
        'USN: $usn\r\n'
        'BOOTID.UPNP.ORG: $_bootId\r\n'
        'CONFIGID.UPNP.ORG: 1\r\n'
        'CONTENT-LENGTH: 0\r\n'
        '\r\n';
  }

  void _sendAliveBurst() {
    final socket = _socket;
    if (socket == null || _stopped) return;

    final localIp = resolveLocalIpForPeer(null);
    if (localIp == null) return;
    final location = 'http://$localIp:$httpPort/dlna/device.xml';

    for (final target in _targets) {
      final packet =
          'NOTIFY * HTTP/1.1\r\n'
          'HOST: 239.255.255.250:1900\r\n'
          'CACHE-CONTROL: max-age=$maxAgeSeconds\r\n'
          'LOCATION: $location\r\n'
          'NT: ${target.type}\r\n'
          'NTS: ssdp:alive\r\n'
          'SERVER: $serverHeader\r\n'
          'USN: ${target.usn}\r\n'
          'BOOTID.UPNP.ORG: $_bootId\r\n'
          'CONFIGID.UPNP.ORG: 1\r\n'
          '\r\n';
      _sendPacket(packet, multicastAddress, ssdpPort);
    }
  }

  void _sendByebyeBurst() {
    for (final target in _targets) {
      final packet =
          'NOTIFY * HTTP/1.1\r\n'
          'HOST: 239.255.255.250:1900\r\n'
          'NT: ${target.type}\r\n'
          'NTS: ssdp:byebye\r\n'
          'USN: ${target.usn}\r\n'
          'BOOTID.UPNP.ORG: $_bootId\r\n'
          'CONFIGID.UPNP.ORG: 1\r\n'
          '\r\n';
      _sendPacket(packet, multicastAddress, ssdpPort);
    }
  }

  void _sendPacket(String payload, InternetAddress destination, int port) {
    final socket = _socket;
    if (socket == null) return;
    try {
      socket.send(utf8.encode(payload), destination, port);
    } catch (_) {
      // Ignore transient UDP send failures.
    }
  }
}
