import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../utils/app_logger.dart';
import '../../utils/device_channel.dart';
import '../../utils/device_identity.dart';
import '../../utils/happy_eyeballs.dart';
import '../../utils/platform_detector.dart';
import '../base_shared_preferences_service.dart';
import 'dlna_ssdp_server.dart';
import 'dlna_xml.dart';

const String _dlnaUdnPrefKey = 'dlna_device_udn';

enum DlnaTransportState {
  noMediaPresent('NO_MEDIA_PRESENT'),
  stopped('STOPPED'),
  transitioning('TRANSITIONING'),
  playing('PLAYING'),
  pausedPlayback('PAUSED_PLAYBACK');

  const DlnaTransportState(this.upnpName);
  final String upnpName;
}

class DlnaPlaybackSnapshot {
  final DlnaTransportState transportState;
  final Duration position;
  final Duration duration;
  final int volume;
  final bool muted;
  final bool isLive;
  final bool seekable;

  const DlnaPlaybackSnapshot({
    this.transportState = DlnaTransportState.noMediaPresent,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 100,
    this.muted = false,
    this.isLive = false,
    this.seekable = false,
  });
}

abstract class DlnaPlaybackDelegate {
  Future<void> loadMedia(DlnaMediaMetadata media, {required bool autoPlay});
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(int volume);
  Future<void> setMute(bool muted);
  Future<void> closeScreen();
  DlnaPlaybackSnapshot get snapshot;
}

enum _GenaServiceKind { avTransport, renderingControl }

class _GenaSubscription {
  _GenaSubscription({required this.sid, required this.kind, required this.callbackUri, required this.expiresAt});

  final String sid;
  final _GenaServiceKind kind;
  final Uri callbackUri;
  DateTime expiresAt;
  int sequence = 0;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Android TV-only DLNA / UPnP Digital Media Renderer (DMR) service.
class DlnaReceiverService extends ChangeNotifier {
  DlnaReceiverService({
    this.isSupportedOverride,
    this.udnProvider,
    this.friendlyNameProvider,
    this.acquireMulticastLock,
    this.releaseMulticastLock,
    this.onLaunchCastPlayer,
    this.enableSsdp = true,
    InternetAddress? bindAddress,
    this.preferredPort = 49152,
    this.stopCloseDelay = const Duration(milliseconds: 1500),
    http.Client? eventHttpClient,
    HttpClient? relayHttpClient,
    this.allowLoopbackRelayTargetsForTesting = false,
  }) : _bindAddress = bindAddress ?? InternetAddress.anyIPv4,
       _eventHttpClient = eventHttpClient ?? http.Client(),
       _ownsEventHttpClient = eventHttpClient == null,
       _relayHttpClient = relayHttpClient,
       _ownsRelayHttpClient = relayHttpClient == null;

  static bool isPlatformSupported({bool? isAndroidOverride, bool? isTvOverride}) =>
      (isAndroidOverride ?? Platform.isAndroid) && (isTvOverride ?? PlatformDetector.isTV());

  final bool? isSupportedOverride;
  final Future<String> Function()? udnProvider;
  final Future<String> Function()? friendlyNameProvider;
  final Future<bool> Function()? acquireMulticastLock;
  final Future<void> Function()? releaseMulticastLock;
  final Future<void> Function(DlnaMediaMetadata media)? onLaunchCastPlayer;
  final bool enableSsdp;
  final InternetAddress _bindAddress;
  final int preferredPort;
  final Duration stopCloseDelay;
  final http.Client _eventHttpClient;
  final bool _ownsEventHttpClient;
  HttpClient? _relayHttpClient;
  final bool _ownsRelayHttpClient;
  @visibleForTesting
  final bool allowLoopbackRelayTargetsForTesting;
  final Map<String, Uri> _relayTargets = <String, Uri>{};

  static const _uuid = Uuid();

  Future<void> _opQueue = Future<void>.value();
  bool _disposed = false;

  HttpServer? _httpServer;
  DlnaSsdpServer? _ssdpServer;
  bool _multicastLockHeld = false;

  String? _udn;
  String? _friendlyName;

  DlnaMediaMetadata? _currentMedia;
  DlnaMediaMetadata? _nextMedia;
  DlnaPlaybackDelegate? _delegate;
  bool _launchingPlayer = false;
  Timer? _launchGuardTimer;
  Timer? _stopCloseTimer;

  bool _desiredPlaying = false;
  Duration? _pendingSeek;
  int _volume = 100;
  bool _muted = false;
  DlnaTransportState _fallbackTransportState = DlnaTransportState.noMediaPresent;

  final Map<String, _GenaSubscription> _subscriptions = {};
  String? _lastAvEventKey;
  String? _lastRcEventKey;

  bool get isSupported => isSupportedOverride ?? isPlatformSupported();
  bool get isRunning => _httpServer != null;
  int? get port => _httpServer?.port;
  String? get udn => _udn;
  String? get friendlyName => _friendlyName;
  DlnaMediaMetadata? get currentMedia => _currentMedia;
  DlnaMediaMetadata? get nextMedia => _nextMedia;
  bool get hasActiveDelegate => _delegate != null;

  Future<void> _enqueueOp(Future<void> Function() action) {
    final next = _opQueue.catchError((_) {}).then((_) async {
      if (_disposed) return;
      await action();
    });
    _opQueue = next.catchError((_) {});
    return next;
  }

  Future<void> setEnabled(bool enabled) {
    return _enqueueOp(() async {
      if (enabled && isSupported) {
        await _startInternal();
      } else {
        await _stopInternal();
      }
    });
  }

  Future<void> start() => setEnabled(true);

  Future<void> stop() => _enqueueOp(_stopInternal);

  Future<void> _startInternal() async {
    if (_disposed || !isSupported || _httpServer != null) return;

    try {
      _udn ??= await (udnProvider != null ? udnProvider!() : _defaultUdnProvider());
      _friendlyName ??= await (friendlyNameProvider != null ? friendlyNameProvider!() : _defaultFriendlyNameProvider());

      if (acquireMulticastLock != null) {
        _multicastLockHeld = await acquireMulticastLock!();
      } else if (Platform.isAndroid) {
        _multicastLockHeld = await _invokeAcquireMulticastLock();
      }

      final httpServer = await _bindHttpServer();
      _httpServer = httpServer;
      httpServer.listen(
        _handleHttpRequest,
        onError: (Object error, StackTrace stackTrace) {
          appLogger.w('DLNA HTTP server error', error: error, stackTrace: stackTrace);
        },
      );

      if (enableSsdp) {
        final ssdp = DlnaSsdpServer(udn: _udn!, httpPort: httpServer.port);
        try {
          await ssdp.start();
          _ssdpServer = ssdp;
        } catch (e, st) {
          appLogger.w('DLNA SSDP start failed (discovery disabled, HTTP still listening)', error: e, stackTrace: st);
        }
      }

      appLogger.i('DLNA receiver started ("$_friendlyName", port: ${httpServer.port}, udn: $_udn)');
      if (!_disposed) notifyListeners();
    } catch (e, st) {
      appLogger.w('Failed to start DLNA receiver', error: e, stackTrace: st);
      await _stopInternal();
    }
  }

  Future<void> _stopInternal() async {
    _stopCloseTimer?.cancel();
    _stopCloseTimer = null;
    _clearLaunchingGuard();

    final delegate = _delegate;
    _delegate = null;
    if (delegate != null) {
      try {
        await delegate.closeScreen();
      } catch (e) {
        appLogger.w('DLNA failed closing cast player on stop', error: e);
      }
    }

    _currentMedia = null;
    _nextMedia = null;
    _pendingSeek = null;
    _desiredPlaying = false;
    _fallbackTransportState = DlnaTransportState.noMediaPresent;
    _subscriptions.clear();
    _relayTargets.clear();
    _lastAvEventKey = null;
    _lastRcEventKey = null;
    if (_ownsRelayHttpClient) {
      _relayHttpClient?.close(force: true);
      _relayHttpClient = null;
    }

    final ssdp = _ssdpServer;
    _ssdpServer = null;
    if (ssdp != null) {
      await ssdp.stop();
    }

    final httpServer = _httpServer;
    _httpServer = null;
    if (httpServer != null) {
      await httpServer.close(force: true);
    }

    if (_multicastLockHeld) {
      _multicastLockHeld = false;
      if (releaseMulticastLock != null) {
        await releaseMulticastLock!();
      } else if (Platform.isAndroid) {
        await _invokeReleaseMulticastLock();
      }
    }

    if (!_disposed) notifyListeners();
  }

  Future<HttpServer> _bindHttpServer() async {
    if (preferredPort > 0) {
      try {
        return await HttpServer.bind(_bindAddress, preferredPort, shared: false);
      } on SocketException {
        // Preferred port occupied; bind any ephemeral port cleanly.
      }
    }
    return HttpServer.bind(_bindAddress, 0, shared: false);
  }

  static Future<String> _defaultUdnProvider() async {
    try {
      final prefs = await BaseSharedPreferencesService.sharedCache();
      final existing = prefs.getString(_dlnaUdnPrefKey)?.trim();
      if (existing != null && existing.isNotEmpty) return existing;
      final generated = _uuid.v4();
      await prefs.setString(_dlnaUdnPrefKey, generated);
      return generated;
    } catch (_) {
      return _uuid.v4();
    }
  }

  static Future<String> _defaultFriendlyNameProvider() async {
    try {
      final identity = await DeviceIdentityService.resolve();
      final name = identity.deviceName?.trim() ?? '';
      if (name.isEmpty) return 'DSPLAY TV';
      if (name.toLowerCase().startsWith('dsplay')) return name;
      return 'DSPLAY ($name)';
    } catch (_) {
      return 'DSPLAY TV';
    }
  }

  static Future<bool> _invokeAcquireMulticastLock() async {
    try {
      return await deviceChannel.invokeMethod<bool>('acquireMulticastLock') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      appLogger.w('DLNA acquireMulticastLock failed', error: e);
      return false;
    }
  }

  static Future<void> _invokeReleaseMulticastLock() async {
    try {
      await deviceChannel.invokeMethod<bool>('releaseMulticastLock');
    } on MissingPluginException {
      // Ignore on unsupported hosts/tests.
    } on PlatformException catch (e) {
      appLogger.w('DLNA releaseMulticastLock failed', error: e);
    }
  }

  void attachDelegate(DlnaPlaybackDelegate delegate) {
    _delegate = delegate;
    _clearLaunchingGuard();
    _stopCloseTimer?.cancel();
    _stopCloseTimer = null;

    unawaited(_syncAttachedDelegate(delegate));
  }

  Future<void> _syncAttachedDelegate(DlnaPlaybackDelegate delegate) async {
    try {
      await delegate.setVolume(_volume);
      await delegate.setMute(_muted);
      final targetMedia = _currentMedia;
      if (targetMedia != null) {
        await delegate.loadMedia(targetMedia, autoPlay: _desiredPlaying);
      }
      final seekTarget = _pendingSeek;
      _pendingSeek = null;
      if (seekTarget != null) {
        await delegate.seek(seekTarget);
      }
      if (!_desiredPlaying && targetMedia != null) {
        await delegate.pause();
      }
    } catch (e, st) {
      appLogger.w('DLNA failed to sync newly attached delegate', error: e, stackTrace: st);
    }
    notifyPlaybackStateChanged();
  }

  void detachDelegate(DlnaPlaybackDelegate delegate) {
    if (!identical(_delegate, delegate)) return;
    _delegate = null;
    if (_fallbackTransportState == DlnaTransportState.playing ||
        _fallbackTransportState == DlnaTransportState.pausedPlayback ||
        _fallbackTransportState == DlnaTransportState.transitioning) {
      _fallbackTransportState = DlnaTransportState.stopped;
    }
    _pushEventUpdates(force: false);
  }

  void notifyPlaybackStateChanged() {
    final snap = _currentSnapshot();
    _volume = snap.volume.clamp(0, 100);
    _muted = snap.muted;
    _pushEventUpdates(force: false);
  }

  void handlePlaybackCompleted() {
    final next = _nextMedia;
    if (next != null) {
      _currentMedia = next;
      _nextMedia = null;
      _desiredPlaying = true;
      _pendingSeek = null;
      _fallbackTransportState = DlnaTransportState.transitioning;
      final delegate = _delegate;
      if (delegate != null) {
        unawaited(delegate.loadMedia(next, autoPlay: true));
      } else {
        _launchCastPlayerIfNeeded(next);
      }
      _pushEventUpdates(force: true);
      return;
    }
    _desiredPlaying = false;
    _fallbackTransportState = DlnaTransportState.stopped;
    _pushEventUpdates(force: true);
  }

  void handleLocalUserExit() {
    _stopCloseTimer?.cancel();
    _stopCloseTimer = null;
    _delegate = null;
    _desiredPlaying = false;
    _pendingSeek = null;
    _fallbackTransportState = DlnaTransportState.stopped;
    _pushEventUpdates(force: true);
  }

  DlnaPlaybackSnapshot _currentSnapshot() {
    final delegate = _delegate;
    if (delegate != null) {
      return delegate.snapshot;
    }
    return DlnaPlaybackSnapshot(
      transportState: _currentMedia == null ? DlnaTransportState.noMediaPresent : _fallbackTransportState,
      position: _pendingSeek ?? Duration.zero,
      duration: Duration.zero,
      volume: _volume,
      muted: _muted,
      isLive: _currentMedia?.isLiveHint ?? false,
      seekable: false,
    );
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final method = request.method.toUpperCase();

      if (method == 'GET' || method == 'HEAD') {
        await _handleGet(request, path);
        return;
      }
      if (method == 'POST') {
        await _handleSoapPost(request, path);
        return;
      }
      if (method == 'SUBSCRIBE') {
        await _handleSubscribe(request, path);
        return;
      }
      if (method == 'UNSUBSCRIBE') {
        await _handleUnsubscribe(request, path);
        return;
      }

      request.response.statusCode = HttpStatus.methodNotAllowed;
      await request.response.close();
    } catch (e, st) {
      appLogger.w('DLNA HTTP request error (${request.method} ${request.uri.path})', error: e, stackTrace: st);
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  static const int _maxRelayTargets = 128;
  static const int _maxHlsPlaylistBytes = 4 * 1024 * 1024;
  static final RegExp _hlsAttributeUriPattern = RegExp(r'''URI=(["'])([^"']+)\1''');

  HttpClient _ensureRelayHttpClient() {
    final existing = _relayHttpClient;
    if (existing != null) return existing;
    final client = HttpClient()
      ..connectionFactory = happyEyeballsConnectionFactory
      ..connectionTimeout = const Duration(seconds: 12)
      ..autoUncompress = false;
    _relayHttpClient = client;
    return client;
  }

  /// Registers [remoteUrl] for loopback-only Happy-Eyeballs proxying and
  /// returns its local `http://127.0.0.1:<port>/dlna/relay?token=...` URL, or
  /// `null` if the server is stopped or [remoteUrl] is invalid/loopback.
  String? buildLocalRelayUrl(String remoteUrl) {
    final server = _httpServer;
    if (server == null || _disposed) return null;

    final parsed = Uri.tryParse(remoteUrl.trim());
    if (parsed == null || (!parsed.isScheme('http') && !parsed.isScheme('https')) || parsed.host.isEmpty) {
      return null;
    }
    if (!allowLoopbackRelayTargetsForTesting && _isLoopbackHost(parsed.host)) {
      return null;
    }

    for (final entry in _relayTargets.entries) {
      if (entry.value == parsed) {
        return 'http://127.0.0.1:${server.port}/dlna/relay?token=${entry.key}';
      }
    }

    if (_relayTargets.length >= _maxRelayTargets) {
      _relayTargets.remove(_relayTargets.keys.first);
    }
    final token = _uuid.v4().replaceAll('-', '');
    _relayTargets[token] = parsed;
    return 'http://127.0.0.1:${server.port}/dlna/relay?token=$token';
  }

  static bool _isLoopbackHost(String host) {
    final normalized = host.trim().toLowerCase();
    if (normalized == 'localhost' || normalized == '127.0.0.1' || normalized == '::1') {
      return true;
    }
    final addr = InternetAddress.tryParse(normalized);
    return addr != null && addr.isLoopback;
  }

  Future<void> _handleGet(HttpRequest request, String path) async {
    if (path == '/dlna/relay') {
      await _handleRelayRequest(request);
      return;
    }

    String? body;
    switch (path) {
      case '/dlna/device.xml':
        final baseUrl = await _resolveBaseUrl(request);
        body = buildDeviceDescriptionXml(udn: _udn ?? '', friendlyName: _friendlyName ?? 'DSPLAY TV', baseUrl: baseUrl);
      case '/dlna/avtransport.xml':
        body = buildAvTransportScpdXml();
      case '/dlna/rendering.xml':
        body = buildRenderingControlScpdXml();
      case '/dlna/connmgr.xml':
        body = buildConnectionManagerScpdXml();
      default:
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
    }

    await _sendXmlResponse(request.response, HttpStatus.ok, body);
  }

  static bool _isHlsPlaylist(Uri effectiveUri, String? mimeType) {
    final path = effectiveUri.path.toLowerCase();
    if (path.endsWith('.m3u8') || path.endsWith('.m3u')) return true;
    final lowerMime = mimeType?.toLowerCase() ?? '';
    return lowerMime.contains('mpegurl');
  }

  Future<void> _handleRelayRequest(HttpRequest request) async {
    final remoteAddr = request.connectionInfo?.remoteAddress;
    if (remoteAddr == null || !remoteAddr.isLoopback) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }

    final token = request.uri.queryParameters['token'];
    final targetUri = token == null ? null : _relayTargets[token];
    if (targetUri == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final client = _ensureRelayHttpClient();
    HttpClientRequest? upstreamReq;
    var responseStarted = false;
    var streamCompleted = false;

    try {
      upstreamReq = await client.openUrl(request.method, targetUri);
      upstreamReq.followRedirects = true;
      upstreamReq.maxRedirects = 8;

      for (final headerName in const [
        HttpHeaders.rangeHeader,
        HttpHeaders.ifRangeHeader,
        HttpHeaders.acceptHeader,
        HttpHeaders.userAgentHeader,
      ]) {
        final values = request.headers[headerName];
        if (values != null && values.isNotEmpty) {
          upstreamReq.headers.set(headerName, values.join(', '));
        }
      }

      final upstreamRes = await upstreamReq.close();
      var effectiveUri = targetUri;
      for (final redirect in upstreamRes.redirects) {
        effectiveUri = effectiveUri.resolveUri(redirect.location);
      }

      if (request.method.toUpperCase() == 'GET' &&
          upstreamRes.statusCode == HttpStatus.ok &&
          _isHlsPlaylist(effectiveUri, upstreamRes.headers.contentType?.mimeType)) {
        final builder = BytesBuilder(copy: false);
        await for (final chunk in upstreamRes) {
          if (builder.length + chunk.length > _maxHlsPlaylistBytes) {
            upstreamReq.abort();
            request.response.statusCode = HttpStatus.badGateway;
            await request.response.close();
            return;
          }
          builder.add(chunk);
        }

        final originalText = utf8.decode(builder.takeBytes(), allowMalformed: true);
        final rewritten = _rewriteHlsPlaylist(originalText, effectiveUri);
        final encoded = utf8.encode(rewritten);
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl; charset=utf-8');
        request.response.headers.set(HttpHeaders.contentLengthHeader, '${encoded.length}');
        request.response.add(encoded);
        streamCompleted = true;
        await request.response.close();
        return;
      }

      responseStarted = true;
      request.response.statusCode = upstreamRes.statusCode;
      for (final headerName in const [
        HttpHeaders.contentTypeHeader,
        HttpHeaders.contentLengthHeader,
        HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader,
        HttpHeaders.etagHeader,
        HttpHeaders.lastModifiedHeader,
      ]) {
        final values = upstreamRes.headers[headerName];
        if (values != null && values.isNotEmpty) {
          request.response.headers.set(headerName, values.join(', '));
        }
      }

      if (request.method.toUpperCase() == 'HEAD') {
        await upstreamRes.drain<void>();
        streamCompleted = true;
        await request.response.close();
        return;
      }

      request.response.bufferOutput = false;
      final activeReq = upstreamReq;
      unawaited(
        request.response.done.then<void>((_) {}, onError: (_) {}).whenComplete(() {
          if (!streamCompleted) {
            try {
              activeReq.abort();
            } catch (_) {}
          }
        }),
      );

      await request.response.addStream(upstreamRes);
      streamCompleted = true;
      await request.response.close();
    } catch (e) {
      appLogger.w('DLNA relay error for $targetUri', error: e);
      try {
        upstreamReq?.abort();
      } catch (_) {}
      if (!responseStarted) {
        try {
          request.response.statusCode = HttpStatus.badGateway;
          await request.response.close();
        } catch (_) {}
      } else {
        try {
          await request.response.close();
        } catch (_) {}
      }
    }
  }

  String _rewriteHlsPlaylist(String playlist, Uri baseUri) {
    final hasTrailingNewline = playlist.endsWith('\n');
    final lines = const LineSplitter().convert(playlist);
    final out = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        out.add(line);
      } else if (trimmed.startsWith('#')) {
        out.add(
          line.replaceAllMapped(_hlsAttributeUriPattern, (match) {
            final quote = match.group(1)!;
            final rawRef = match.group(2)!;
            final resolved = baseUri.resolve(rawRef).toString();
            final proxied = buildLocalRelayUrl(resolved) ?? resolved;
            return 'URI=$quote$proxied$quote';
          }),
        );
      } else {
        final resolved = baseUri.resolve(trimmed).toString();
        out.add(buildLocalRelayUrl(resolved) ?? resolved);
      }
    }
    final joined = out.join('\n');
    return hasTrailingNewline ? '$joined\n' : joined;
  }

  Future<String> _resolveBaseUrl(HttpRequest request) async {
    final hostHeader = request.headers.value(HttpHeaders.hostHeader)?.trim();
    if (hostHeader != null && hostHeader.isNotEmpty) {
      return 'http://$hostHeader';
    }
    final localIp =
        await _ssdpServer?.refreshAndResolveLocalIpForPeer(request.connectionInfo?.remoteAddress) ?? '127.0.0.1';
    return 'http://$localIp:${_httpServer?.port ?? 0}';
  }

  Future<void> _handleSoapPost(HttpRequest request, String path) async {
    final rawBody = await utf8.decoder.bind(request).join();
    final soapAction = request.headers.value('SOAPACTION');

    DlnaSoapRequest soap;
    try {
      soap = parseSoapRequest(rawBody, soapActionHeader: soapAction);
    } catch (e) {
      appLogger.w('DLNA invalid SOAP XML on $path', error: e);
      await _sendXmlResponse(
        request.response,
        HttpStatus.internalServerError,
        buildSoapFaultXml(errorCode: 402, errorDescription: 'Invalid Args'),
      );
      return;
    }

    switch (path) {
      case '/dlna/avtransport/control':
        await _handleAvTransportAction(request.response, soap);
      case '/dlna/rendering/control':
        await _handleRenderingControlAction(request.response, soap);
      case '/dlna/connmgr/control':
        await _handleConnectionManagerAction(request.response, soap);
      default:
        await _sendXmlResponse(
          request.response,
          HttpStatus.notFound,
          buildSoapFaultXml(errorCode: 401, errorDescription: 'Invalid Action'),
        );
    }
  }

  Future<void> _handleAvTransportAction(HttpResponse response, DlnaSoapRequest soap) async {
    switch (soap.actionName) {
      case 'SetAVTransportURI':
        final uri = (soap.arguments['CurrentURI'] ?? '').trim();
        final rawMeta = soap.arguments['CurrentURIMetaData'] ?? '';
        _stopCloseTimer?.cancel();
        _stopCloseTimer = null;

        if (uri.isEmpty) {
          _currentMedia = null;
          _nextMedia = null;
          _desiredPlaying = false;
          _pendingSeek = null;
          _fallbackTransportState = DlnaTransportState.noMediaPresent;
          final delegate = _delegate;
          if (delegate != null) {
            await delegate.stop();
            await delegate.closeScreen();
          }
          _pushEventUpdates(force: true);
          await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);
          return;
        }

        final media = parseDidlLiteMetadata(uri: uri, rawMetadata: rawMeta);
        _currentMedia = media;
        _nextMedia = null;
        _desiredPlaying = true;
        _pendingSeek = null;
        _fallbackTransportState = DlnaTransportState.transitioning;

        final delegate = _delegate;
        if (delegate != null) {
          await delegate.loadMedia(media, autoPlay: true);
        } else {
          _launchCastPlayerIfNeeded(media);
        }
        _pushEventUpdates(force: true);
        await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);

      case 'SetNextAVTransportURI':
        final nextUri = (soap.arguments['NextURI'] ?? '').trim();
        final nextMeta = soap.arguments['NextURIMetaData'] ?? '';
        _nextMedia = nextUri.isEmpty ? null : parseDidlLiteMetadata(uri: nextUri, rawMetadata: nextMeta);
        await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);

      case 'Play':
        _stopCloseTimer?.cancel();
        _stopCloseTimer = null;
        _desiredPlaying = true;
        final delegate = _delegate;
        if (delegate != null) {
          await delegate.play();
        } else if (_currentMedia != null) {
          _fallbackTransportState = DlnaTransportState.playing;
          _launchCastPlayerIfNeeded(_currentMedia!);
        }
        _pushEventUpdates(force: false);
        await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);

      case 'Pause':
        _desiredPlaying = false;
        final delegate = _delegate;
        if (delegate != null) {
          await delegate.pause();
        } else if (_currentMedia != null) {
          _fallbackTransportState = DlnaTransportState.pausedPlayback;
        }
        _pushEventUpdates(force: false);
        await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);

      case 'Stop':
        _desiredPlaying = false;
        _pendingSeek = null;
        _fallbackTransportState = DlnaTransportState.stopped;
        final delegate = _delegate;
        if (delegate != null) {
          await delegate.stop();
          _scheduleStopClose(delegate);
        }
        _pushEventUpdates(force: true);
        await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);

      case 'Seek':
        final unit = (soap.arguments['Unit'] ?? 'REL_TIME').trim().toUpperCase();
        final targetText = (soap.arguments['Target'] ?? '').trim();
        if (unit != 'REL_TIME' && unit != 'ABS_TIME' && unit.isNotEmpty) {
          await _sendXmlResponse(
            response,
            HttpStatus.internalServerError,
            buildSoapFaultXml(errorCode: 710, errorDescription: 'Seek mode not supported'),
          );
          return;
        }
        final target = parseDlnaDuration(targetText);
        if (target == null) {
          await _sendXmlResponse(
            response,
            HttpStatus.internalServerError,
            buildSoapFaultXml(errorCode: 402, errorDescription: 'Invalid Args'),
          );
          return;
        }
        final delegate = _delegate;
        if (delegate != null) {
          await delegate.seek(target);
        } else {
          _pendingSeek = target;
        }
        await _sendSoapOk(response, kDlnaAvTransportServiceType, soap.actionName);

      case 'GetTransportInfo':
        final snap = _currentSnapshot();
        await _sendSoapOk(
          response,
          kDlnaAvTransportServiceType,
          soap.actionName,
          arguments: {
            'CurrentTransportState': snap.transportState.upnpName,
            'CurrentTransportStatus': 'OK',
            'CurrentSpeed': '1',
          },
        );

      case 'GetPositionInfo':
        final snap = _currentSnapshot();
        final durationStr = formatDlnaDuration(snap.duration);
        final posStr = formatDlnaDuration(snap.position);
        await _sendSoapOk(
          response,
          kDlnaAvTransportServiceType,
          soap.actionName,
          arguments: {
            'Track': _currentMedia == null ? '0' : '1',
            'TrackDuration': durationStr,
            'TrackMetaData': _currentMedia?.rawMetadata ?? '',
            'TrackURI': _currentMedia?.uri ?? '',
            'RelTime': posStr,
            'AbsTime': posStr,
            'RelCount': '${snap.position.inSeconds}',
            'AbsCount': '${snap.position.inSeconds}',
          },
        );

      case 'GetMediaInfo':
        final snap = _currentSnapshot();
        await _sendSoapOk(
          response,
          kDlnaAvTransportServiceType,
          soap.actionName,
          arguments: {
            'NrTracks': _currentMedia == null ? '0' : '1',
            'MediaDuration': formatDlnaDuration(snap.duration),
            'CurrentURI': _currentMedia?.uri ?? '',
            'CurrentURIMetaData': _currentMedia?.rawMetadata ?? '',
            'NextURI': _nextMedia?.uri ?? '',
            'NextURIMetaData': _nextMedia?.rawMetadata ?? '',
            'PlayMedium': 'NETWORK',
            'RecordMedium': 'NOT_IMPLEMENTED',
            'WriteStatus': 'NOT_IMPLEMENTED',
          },
        );

      case 'GetDeviceCapabilities':
        await _sendSoapOk(
          response,
          kDlnaAvTransportServiceType,
          soap.actionName,
          arguments: {'PlayMedia': 'NONE,NETWORK', 'RecMedia': 'NOT_IMPLEMENTED', 'RecQualityModes': 'NOT_IMPLEMENTED'},
        );

      case 'GetTransportSettings':
        await _sendSoapOk(
          response,
          kDlnaAvTransportServiceType,
          soap.actionName,
          arguments: {'PlayMode': 'NORMAL', 'RecQualityMode': 'NOT_IMPLEMENTED'},
        );

      case 'GetCurrentTransportActions':
        await _sendSoapOk(
          response,
          kDlnaAvTransportServiceType,
          soap.actionName,
          arguments: {'Actions': 'Play,Pause,Stop,Seek'},
        );

      default:
        await _sendXmlResponse(
          response,
          HttpStatus.internalServerError,
          buildSoapFaultXml(errorCode: 401, errorDescription: 'Invalid Action'),
        );
    }
  }

  Future<void> _handleRenderingControlAction(HttpResponse response, DlnaSoapRequest soap) async {
    switch (soap.actionName) {
      case 'GetVolume':
        final snap = _currentSnapshot();
        await _sendSoapOk(
          response,
          kDlnaRenderingControlServiceType,
          soap.actionName,
          arguments: {'CurrentVolume': '${snap.volume.clamp(0, 100)}'},
        );

      case 'SetVolume':
        final parsed = int.tryParse((soap.arguments['DesiredVolume'] ?? '').trim());
        if (parsed == null) {
          await _sendXmlResponse(
            response,
            HttpStatus.internalServerError,
            buildSoapFaultXml(errorCode: 402, errorDescription: 'Invalid Args'),
          );
          return;
        }
        final clamped = parsed.clamp(0, 100);
        _volume = clamped;
        final delegate = _delegate;
        if (delegate != null) {
          await delegate.setVolume(clamped);
        }
        _pushEventUpdates(force: false);
        await _sendSoapOk(response, kDlnaRenderingControlServiceType, soap.actionName);

      case 'GetMute':
        final snap = _currentSnapshot();
        await _sendSoapOk(
          response,
          kDlnaRenderingControlServiceType,
          soap.actionName,
          arguments: {'CurrentMute': snap.muted ? '1' : '0'},
        );

      case 'SetMute':
        final raw = (soap.arguments['DesiredMute'] ?? '').trim().toLowerCase();
        final muted = raw == '1' || raw == 'true' || raw == 'yes';
        _muted = muted;
        final delegate = _delegate;
        if (delegate != null) {
          await delegate.setMute(muted);
        }
        _pushEventUpdates(force: false);
        await _sendSoapOk(response, kDlnaRenderingControlServiceType, soap.actionName);

      case 'ListPresets':
        await _sendSoapOk(
          response,
          kDlnaRenderingControlServiceType,
          soap.actionName,
          arguments: {'CurrentPresetNameList': 'FactoryDefaults'},
        );

      case 'SelectPreset':
        await _sendSoapOk(response, kDlnaRenderingControlServiceType, soap.actionName);

      default:
        await _sendXmlResponse(
          response,
          HttpStatus.internalServerError,
          buildSoapFaultXml(errorCode: 401, errorDescription: 'Invalid Action'),
        );
    }
  }

  Future<void> _handleConnectionManagerAction(HttpResponse response, DlnaSoapRequest soap) async {
    switch (soap.actionName) {
      case 'GetProtocolInfo':
        await _sendSoapOk(
          response,
          kDlnaConnectionManagerServiceType,
          soap.actionName,
          arguments: {'Source': '', 'Sink': kDlnaSinkProtocolInfo},
        );

      case 'GetCurrentConnectionIDs':
        await _sendSoapOk(
          response,
          kDlnaConnectionManagerServiceType,
          soap.actionName,
          arguments: {'ConnectionIDs': '0'},
        );

      case 'GetCurrentConnectionInfo':
        await _sendSoapOk(
          response,
          kDlnaConnectionManagerServiceType,
          soap.actionName,
          arguments: {
            'RcsID': '0',
            'AVTransportID': '0',
            'ProtocolInfo': _currentMedia?.protocolInfo ?? '',
            'PeerConnectionManager': '',
            'PeerConnectionID': '-1',
            'Direction': 'Input',
            'Status': 'OK',
          },
        );

      default:
        await _sendXmlResponse(
          response,
          HttpStatus.internalServerError,
          buildSoapFaultXml(errorCode: 401, errorDescription: 'Invalid Action'),
        );
    }
  }

  Future<void> _handleSubscribe(HttpRequest request, String path) async {
    final kind = switch (path) {
      '/dlna/avtransport/event' => _GenaServiceKind.avTransport,
      '/dlna/rendering/event' => _GenaServiceKind.renderingControl,
      _ => null,
    };
    if (kind == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final timeoutSeconds = _parseGenaTimeout(request.headers.value('TIMEOUT'));
    final existingSid = request.headers.value('SID')?.trim();
    final callbackHeader = request.headers.value('CALLBACK');

    if (callbackHeader == null && existingSid != null && existingSid.isNotEmpty) {
      final sub = _subscriptions[existingSid];
      if (sub == null || sub.kind != kind) {
        request.response.statusCode = HttpStatus.preconditionFailed;
        await request.response.close();
        return;
      }
      sub.expiresAt = DateTime.now().add(Duration(seconds: timeoutSeconds));
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.set('SID', sub.sid)
        ..headers.set('TIMEOUT', 'Second-$timeoutSeconds')
        ..headers.set('SERVER', 'Android/14 UPnP/1.0 DSPLAY/1.0');
      await request.response.close();
      return;
    }

    final callbackUri = _parseGenaCallbackUri(callbackHeader);
    if (callbackUri == null) {
      request.response.statusCode = HttpStatus.preconditionFailed;
      await request.response.close();
      return;
    }

    final sid = 'uuid:${_uuid.v4()}';
    final subscription = _GenaSubscription(
      sid: sid,
      kind: kind,
      callbackUri: callbackUri,
      expiresAt: DateTime.now().add(Duration(seconds: timeoutSeconds)),
    );
    _subscriptions[sid] = subscription;

    request.response
      ..statusCode = HttpStatus.ok
      ..headers.set('SID', sid)
      ..headers.set('TIMEOUT', 'Second-$timeoutSeconds')
      ..headers.set('SERVER', 'Android/14 UPnP/1.0 DSPLAY/1.0');
    await request.response.close();

    // Send initial state event (SEQ: 0) asynchronously after SUBSCRIBE 200 OK.
    final payload = _buildEventPayload(kind);
    unawaited(_deliverGenaEvent(subscription, payload));
  }

  Future<void> _handleUnsubscribe(HttpRequest request, String path) async {
    final sid = request.headers.value('SID')?.trim();
    if (sid == null || !_subscriptions.containsKey(sid)) {
      request.response.statusCode = HttpStatus.preconditionFailed;
      await request.response.close();
      return;
    }
    _subscriptions.remove(sid);
    request.response.statusCode = HttpStatus.ok;
    await request.response.close();
  }

  static int _parseGenaTimeout(String? header) {
    if (header == null || header.trim().isEmpty) return 1800;
    final match = RegExp(r'Second-(\d+|infinite)', caseSensitive: false).firstMatch(header);
    if (match == null) return 1800;
    final raw = match.group(1)!.toLowerCase();
    if (raw == 'infinite') return 86400;
    final parsed = int.tryParse(raw);
    if (parsed == null) return 1800;
    return parsed.clamp(60, 86400);
  }

  static Uri? _parseGenaCallbackUri(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    for (final match in RegExp(r'<([^>]+)>').allMatches(header)) {
      final uri = Uri.tryParse(match.group(1)!.trim());
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
        return uri;
      }
    }
    return null;
  }

  void _clearLaunchingGuard() {
    _launchingPlayer = false;
    _launchGuardTimer?.cancel();
    _launchGuardTimer = null;
  }

  void _launchCastPlayerIfNeeded(DlnaMediaMetadata media) {
    final launcher = onLaunchCastPlayer;
    if (launcher == null || _launchingPlayer) return;
    _launchingPlayer = true;
    _launchGuardTimer?.cancel();
    _launchGuardTimer = Timer(const Duration(seconds: 5), () {
      _clearLaunchingGuard();
    });
    unawaited(
      launcher(media).catchError((Object e, StackTrace st) {
        _clearLaunchingGuard();
        appLogger.w('DLNA failed to launch cast player', error: e, stackTrace: st);
      }),
    );
  }

  void _scheduleStopClose(DlnaPlaybackDelegate delegate) {
    _stopCloseTimer?.cancel();
    _stopCloseTimer = Timer(stopCloseDelay, () {
      _stopCloseTimer = null;
      if (_disposed || !identical(_delegate, delegate)) return;
      _delegate = null;
      unawaited(
        delegate.closeScreen().catchError((Object e) {
          appLogger.w('DLNA closeScreen after Stop failed', error: e);
        }),
      );
    });
  }

  void _pushEventUpdates({required bool force}) {
    _subscriptions.removeWhere((_, sub) => sub.isExpired);
    if (_subscriptions.isEmpty) return;

    final snap = _currentSnapshot();
    final avKey = '${snap.transportState.upnpName}|${_currentMedia?.uri ?? ''}|${snap.duration.inSeconds}';
    if (force || avKey != _lastAvEventKey) {
      _lastAvEventKey = avKey;
      final payload = _buildEventPayload(_GenaServiceKind.avTransport, snapshot: snap);
      for (final sub in _subscriptions.values.where((s) => s.kind == _GenaServiceKind.avTransport).toList()) {
        unawaited(_deliverGenaEvent(sub, payload));
      }
    }

    final rcKey = '${snap.volume}|${snap.muted}';
    if (force || rcKey != _lastRcEventKey) {
      _lastRcEventKey = rcKey;
      final payload = _buildEventPayload(_GenaServiceKind.renderingControl, snapshot: snap);
      for (final sub in _subscriptions.values.where((s) => s.kind == _GenaServiceKind.renderingControl).toList()) {
        unawaited(_deliverGenaEvent(sub, payload));
      }
    }
  }

  String _buildEventPayload(_GenaServiceKind kind, {DlnaPlaybackSnapshot? snapshot}) {
    final snap = snapshot ?? _currentSnapshot();
    switch (kind) {
      case _GenaServiceKind.avTransport:
        return buildAvTransportLastChangeXml(
          transportState: snap.transportState.upnpName,
          currentUri: _currentMedia?.uri ?? '',
          currentMetadata: _currentMedia?.rawMetadata ?? '',
          duration: snap.duration,
        );
      case _GenaServiceKind.renderingControl:
        return buildRenderingControlLastChangeXml(volume: snap.volume, muted: snap.muted);
    }
  }

  Future<void> _deliverGenaEvent(_GenaSubscription sub, String xmlBody) async {
    if (_disposed || sub.isExpired) return;
    final seq = sub.sequence++;
    try {
      final request = http.Request('NOTIFY', sub.callbackUri)
        ..headers['CONTENT-TYPE'] = 'text/xml; charset="utf-8"'
        ..headers['NT'] = 'upnp:event'
        ..headers['NTS'] = 'upnp:propchange'
        ..headers['SID'] = sub.sid
        ..headers['SEQ'] = '$seq'
        ..body = xmlBody;
      final streamed = await _eventHttpClient.send(request).timeout(const Duration(seconds: 2));
      await streamed.stream.drain<void>();
      if (streamed.statusCode >= 400) {
        _subscriptions.remove(sub.sid);
      }
    } catch (_) {
      _subscriptions.remove(sub.sid);
    }
  }

  Future<void> _sendSoapOk(
    HttpResponse response,
    String serviceType,
    String actionName, {
    Map<String, String> arguments = const {},
  }) {
    return _sendXmlResponse(
      response,
      HttpStatus.ok,
      buildSoapResponseXml(serviceType: serviceType, actionName: actionName, arguments: arguments),
    );
  }

  Future<void> _sendXmlResponse(HttpResponse response, int statusCode, String xmlBody) async {
    final bytes = utf8.encode(xmlBody);
    response.statusCode = statusCode;
    response.headers.set(HttpHeaders.contentTypeHeader, 'text/xml; charset="utf-8"');
    response.headers.set(HttpHeaders.contentLengthHeader, '${bytes.length}');
    response.headers.set('EXT', '');
    response.headers.set('SERVER', 'Android/14 UPnP/1.0 DSPLAY/1.0');
    response.add(bytes);
    await response.close();
  }

  @override
  void dispose() {
    _disposed = true;
    _clearLaunchingGuard();
    _stopCloseTimer?.cancel();
    _stopCloseTimer = null;
    _subscriptions.clear();
    _relayTargets.clear();
    unawaited(_ssdpServer?.stop());
    _ssdpServer = null;
    unawaited(_httpServer?.close(force: true));
    _httpServer = null;
    if (_ownsRelayHttpClient) {
      _relayHttpClient?.close(force: true);
      _relayHttpClient = null;
    }
    if (_multicastLockHeld) {
      _multicastLockHeld = false;
      if (releaseMulticastLock != null) {
        unawaited(releaseMulticastLock!());
      } else if (Platform.isAndroid) {
        unawaited(_invokeReleaseMulticastLock());
      }
    }
    if (_ownsEventHttpClient) {
      _eventHttpClient.close();
    }
    super.dispose();
  }
}
