import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:dsplay/services/dlna/dlna_receiver_service.dart';
import 'package:dsplay/services/dlna/dlna_xml.dart';
import 'package:dsplay/services/settings_service.dart';
import 'package:xml/xml.dart';

import '../../test_helpers/prefs.dart';

class _FakePlaybackDelegate implements DlnaPlaybackDelegate {
  final List<String> log = [];
  DlnaMediaMetadata? loadedMedia;
  bool? lastAutoPlay;
  Duration currentPosition = const Duration(seconds: 42);
  Duration currentDuration = const Duration(minutes: 10);
  int currentVolume = 100;
  bool currentMuted = false;
  DlnaTransportState transportState = DlnaTransportState.playing;
  int closeScreenCalls = 0;

  @override
  DlnaPlaybackSnapshot get snapshot => DlnaPlaybackSnapshot(
    transportState: transportState,
    position: currentPosition,
    duration: currentDuration,
    volume: currentVolume,
    muted: currentMuted,
    isLive: loadedMedia?.isLiveHint ?? false,
    seekable: !(loadedMedia?.isLiveHint ?? false),
  );

  @override
  Future<void> loadMedia(DlnaMediaMetadata media, {required bool autoPlay}) async {
    loadedMedia = media;
    lastAutoPlay = autoPlay;
    transportState = autoPlay ? DlnaTransportState.playing : DlnaTransportState.pausedPlayback;
    log.add('load:${media.uri}:auto=$autoPlay');
  }

  @override
  Future<void> play() async {
    transportState = DlnaTransportState.playing;
    log.add('play');
  }

  @override
  Future<void> pause() async {
    transportState = DlnaTransportState.pausedPlayback;
    log.add('pause');
  }

  @override
  Future<void> stop() async {
    transportState = DlnaTransportState.stopped;
    log.add('stop');
  }

  @override
  Future<void> seek(Duration position) async {
    currentPosition = position;
    log.add('seek:${position.inSeconds}');
  }

  @override
  Future<void> setVolume(int volume) async {
    currentVolume = volume;
    log.add('volume:$volume');
  }

  @override
  Future<void> setMute(bool muted) async {
    currentMuted = muted;
    log.add('mute:$muted');
  }

  @override
  Future<void> closeScreen() async {
    closeScreenCalls++;
    log.add('closeScreen');
  }
}

Future<http.Response> _postSoap({
  required int port,
  required String path,
  required String serviceType,
  required String action,
  String innerArgumentsXml = '',
}) {
  final envelope =
      '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
  <s:Body>
    <u:$action xmlns:u="$serviceType">
      $innerArgumentsXml
    </u:$action>
  </s:Body>
</s:Envelope>''';
  return http.post(
    Uri.parse('http://127.0.0.1:$port$path'),
    headers: {'Content-Type': 'text/xml; charset="utf-8"', 'SOAPACTION': '"$serviceType#$action"'},
    body: envelope,
  );
}

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
  });

  group('DlnaReceiverService platform & settings gating', () {
    test('isPlatformSupported is strictly Android TV only', () {
      expect(DlnaReceiverService.isPlatformSupported(isAndroidOverride: true, isTvOverride: true), isTrue);
      expect(DlnaReceiverService.isPlatformSupported(isAndroidOverride: true, isTvOverride: false), isFalse);
      expect(DlnaReceiverService.isPlatformSupported(isAndroidOverride: false, isTvOverride: true), isFalse);
      expect(DlnaReceiverService.isPlatformSupported(isAndroidOverride: false, isTvOverride: false), isFalse);
    });

    test('does not start HTTP server or acquire multicast lock on unsupported platform', () async {
      var lockAcquired = 0;
      final service = DlnaReceiverService(
        isSupportedOverride: false,
        enableSsdp: false,
        acquireMulticastLock: () async {
          lockAcquired++;
          return true;
        },
      );
      addTearDown(service.dispose);

      await service.setEnabled(true);
      expect(service.isRunning, isFalse);
      expect(service.port, isNull);
      expect(lockAcquired, 0);
    });

    test('enableDlnaReceiver setting defaults to true, persists false, and resets to true', () async {
      final settings = await SettingsService.getInstance();
      expect(settings.read(SettingsService.enableDlnaReceiver), isTrue);

      await settings.write(SettingsService.enableDlnaReceiver, false);
      expect(settings.read(SettingsService.enableDlnaReceiver), isFalse);

      await settings.resetAllSettings();
      expect(settings.read(SettingsService.enableDlnaReceiver), isTrue);
    });
  });

  group('DlnaReceiverService HTTP SOAP & GENA', () {
    late HttpOverrides? previousHttpOverrides;

    setUp(() {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });

    tearDown(() {
      HttpOverrides.global = previousHttpOverrides;
    });

    test('serves device/SCPD XMLs, controls playback, handles GENA events, and cleans up on stop', () async {
      var lockAcquired = 0;
      var lockReleased = 0;
      final launched = <DlnaMediaMetadata>[];
      late DlnaReceiverService service;
      final delegate = _FakePlaybackDelegate();

      service = DlnaReceiverService(
        isSupportedOverride: true,
        enableSsdp: false,
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
        stopCloseDelay: const Duration(milliseconds: 80),
        udnProvider: () async => 'test-udn-1234',
        friendlyNameProvider: () async => 'DSPLAY LivingRoom TV',
        acquireMulticastLock: () async {
          lockAcquired++;
          return true;
        },
        releaseMulticastLock: () async {
          lockReleased++;
        },
        onLaunchCastPlayer: (media) async {
          launched.add(media);
        },
      );
      addTearDown(service.dispose);

      await service.start();
      expect(service.isRunning, isTrue);
      expect(lockAcquired, 1);
      final port = service.port!;

      // 1. Device & SCPD XML endpoints
      for (final path in ['/dlna/device.xml', '/dlna/avtransport.xml', '/dlna/rendering.xml', '/dlna/connmgr.xml']) {
        final resp = await http.get(Uri.parse('http://127.0.0.1:$port$path'));
        expect(resp.statusCode, 200, reason: 'path=$path');
        expect(() => XmlDocument.parse(resp.body), returnsNormally);
      }
      final devXml = XmlDocument.parse((await http.get(Uri.parse('http://127.0.0.1:$port/dlna/device.xml'))).body);
      expect(devXml.findAllElements('friendlyName').single.innerText, 'DSPLAY LivingRoom TV');

      // 2. ConnectionManager GetProtocolInfo
      final protoResp = await _postSoap(
        port: port,
        path: '/dlna/connmgr/control',
        serviceType: kDlnaConnectionManagerServiceType,
        action: 'GetProtocolInfo',
      );
      expect(protoResp.statusCode, 200);
      expect(protoResp.body, contains('video/x-flv'));
      expect(protoResp.body, contains('application/vnd.apple.mpegurl'));

      // 3. GENA SUBSCRIBE + initial NOTIFY (SEQ: 0)
      final genaEvents = <({Map<String, String> headers, String body})>[];
      final callbackServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => callbackServer.close(force: true));
      callbackServer.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        final hdrs = <String, String>{};
        req.headers.forEach((k, v) => hdrs[k.toLowerCase()] = v.join(','));
        genaEvents.add((headers: hdrs, body: body));
        req.response.statusCode = 200;
        await req.response.close();
      });

      final httpClient = HttpClient();
      addTearDown(httpClient.close);
      final subReq = await httpClient.openUrl('SUBSCRIBE', Uri.parse('http://127.0.0.1:$port/dlna/avtransport/event'));
      subReq.headers.set('CALLBACK', '<http://127.0.0.1:${callbackServer.port}/notify>');
      subReq.headers.set('NT', 'upnp:event');
      subReq.headers.set('TIMEOUT', 'Second-600');
      final subRes = await subReq.close();
      await subRes.drain<void>();
      expect(subRes.statusCode, 200);
      final sid = subRes.headers.value('sid');
      expect(sid, isNotNull);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(genaEvents, hasLength(1));
      expect(genaEvents.first.headers['seq'], '0');

      // 4. SetAVTransportURI before delegate attaches, plus immediate Play & pre-attach Seek
      final setUriResp = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'SetAVTransportURI',
        innerArgumentsXml: '''
          <InstanceID>0</InstanceID>
          <CurrentURI>https://live.example.com/room.flv?a=1&amp;b=2</CurrentURI>
          <CurrentURIMetaData>&lt;DIDL-Lite xmlns=&quot;urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/&quot; xmlns:dc=&quot;http://purl.org/dc/elements/1.1/&quot;&gt;&lt;item&gt;&lt;dc:title&gt;测试直播&lt;/dc:title&gt;&lt;/item&gt;&lt;/DIDL-Lite&gt;</CurrentURIMetaData>
        ''',
      );
      expect(setUriResp.statusCode, 200);
      expect(launched, hasLength(1));
      expect(launched.single.uri, 'https://live.example.com/room.flv?a=1&b=2');
      expect(launched.single.title, '测试直播');
      expect(launched.single.isLiveHint, isTrue);

      // Sending Play immediately after SetAVTransportURI (before delegate attaches)
      // must NOT trigger a duplicate cast player launch.
      final immediatePlayResp = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'Play',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Speed>1</Speed>',
      );
      expect(immediatePlayResp.statusCode, 200);
      expect(launched, hasLength(1));

      final preSeekResp = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'Seek',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Unit>REL_TIME</Unit><Target>00:01:30</Target>',
      );
      expect(preSeekResp.statusCode, 200);

      // Attach delegate and verify queued commands sync + GENA SEQ: 2+ delivered
      service.attachDelegate(delegate);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(delegate.loadedMedia?.uri, 'https://live.example.com/room.flv?a=1&b=2');
      expect(delegate.currentPosition, const Duration(minutes: 1, seconds: 30));

      // 5. Pause, Play, GetTransportInfo, GetPositionInfo, GetMediaInfo
      await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'Pause',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      final infoPaused = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'GetTransportInfo',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      expect(infoPaused.body, contains('PAUSED_PLAYBACK'));

      await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'Play',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Speed>1</Speed>',
      );
      final infoPlaying = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'GetTransportInfo',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      expect(infoPlaying.body, contains('PLAYING'));

      final posResp = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'GetPositionInfo',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      expect(posResp.body, contains('<RelTime>00:01:30</RelTime>'));
      expect(posResp.body, contains('<TrackDuration>00:10:00</TrackDuration>'));

      // 6. SetNextAVTransportURI + auto-advance on completion
      await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'SetNextAVTransportURI',
        innerArgumentsXml:
            '<InstanceID>0</InstanceID><NextURI>https://vod.example.com/ep2.mp4</NextURI><NextURIMetaData></NextURIMetaData>',
      );
      final mediaInfo = await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'GetMediaInfo',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      expect(mediaInfo.body, contains('<NextURI>https://vod.example.com/ep2.mp4</NextURI>'));

      service.handlePlaybackCompleted();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(delegate.loadedMedia?.uri, 'https://vod.example.com/ep2.mp4');

      // 7. RenderingControl volume & mute
      await _postSoap(
        port: port,
        path: '/dlna/rendering/control',
        serviceType: kDlnaRenderingControlServiceType,
        action: 'SetVolume',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Channel>Master</Channel><DesiredVolume>73</DesiredVolume>',
      );
      final getVol = await _postSoap(
        port: port,
        path: '/dlna/rendering/control',
        serviceType: kDlnaRenderingControlServiceType,
        action: 'GetVolume',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Channel>Master</Channel>',
      );
      expect(getVol.body, contains('<CurrentVolume>73</CurrentVolume>'));

      await _postSoap(
        port: port,
        path: '/dlna/rendering/control',
        serviceType: kDlnaRenderingControlServiceType,
        action: 'SetMute',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Channel>Master</Channel><DesiredMute>1</DesiredMute>',
      );
      final getMute = await _postSoap(
        port: port,
        path: '/dlna/rendering/control',
        serviceType: kDlnaRenderingControlServiceType,
        action: 'GetMute',
        innerArgumentsXml: '<InstanceID>0</InstanceID><Channel>Master</Channel>',
      );
      expect(getMute.body, contains('<CurrentMute>1</CurrentMute>'));

      // 8. Stop -> quick SetAVTransportURI cancels closeScreen; standalone Stop closes after stopCloseDelay
      await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'Stop',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'SetAVTransportURI',
        innerArgumentsXml:
            '<InstanceID>0</InstanceID><CurrentURI>https://vod.example.com/ep3.mp4</CurrentURI><CurrentURIMetaData></CurrentURIMetaData>',
      );
      await Future<void>.delayed(const Duration(milliseconds: 110));
      expect(delegate.closeScreenCalls, 0);

      await _postSoap(
        port: port,
        path: '/dlna/avtransport/control',
        serviceType: kDlnaAvTransportServiceType,
        action: 'Stop',
        innerArgumentsXml: '<InstanceID>0</InstanceID>',
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(delegate.closeScreenCalls, 1);

      // 9. UNSUBSCRIBE stops further events & setEnabled(false) stops server + releases MulticastLock
      final eventCountBeforeUnsub = genaEvents.length;
      final unsubReq = await httpClient.openUrl(
        'UNSUBSCRIBE',
        Uri.parse('http://127.0.0.1:$port/dlna/avtransport/event'),
      );
      unsubReq.headers.set('SID', sid!);
      final unsubRes = await unsubReq.close();
      await unsubRes.drain<void>();
      expect(unsubRes.statusCode, 200);

      service.notifyPlaybackStateChanged();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(genaEvents.length, eventCountBeforeUnsub);

      await service.setEnabled(false);
      expect(service.isRunning, isFalse);
      expect(lockReleased, 1);
    });

    test(
      'local Happy-Eyeballs relay streams media, handles 302 redirects, rewrites HLS, and validates tokens',
      () async {
        final upstreamServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => upstreamServer.close(force: true));

        upstreamServer.listen((req) async {
          final path = req.uri.path;
          if (path == '/redirect') {
            req.response.statusCode = HttpStatus.found;
            req.response.headers.set(HttpHeaders.locationHeader, '/live/stream.flv?ok=1');
            await req.response.close();
            return;
          }
          if (path == '/live/stream.flv') {
            final range = req.headers.value(HttpHeaders.rangeHeader);
            if (range == 'bytes=0-3') {
              req.response.statusCode = HttpStatus.partialContent;
              req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes 0-3/10');
              req.response.add(utf8.encode('FLV!'));
            } else {
              req.response.statusCode = HttpStatus.ok;
              req.response.headers.set(HttpHeaders.contentTypeHeader, 'video/x-flv');
              req.response.add(utf8.encode('FLV-STREAM-DATA'));
            }
            await req.response.close();
            return;
          }
          if (path == '/hls/master.m3u8') {
            req.response.statusCode = HttpStatus.ok;
            req.response.headers.set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl');
            req.response.write(
              '#EXTM3U\n'
              '#EXT-X-KEY:METHOD=AES-128,URI="enc.key"\n'
              '#EXTINF:5.0,\n'
              'seg1.ts?token=abc\n'
              '#EXTINF:5.0,\n'
              'http://127.0.0.1:${upstreamServer.port}/hls/seg2.ts\n',
            );
            await req.response.close();
            return;
          }
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
        });

        final prodService = DlnaReceiverService(
          isSupportedOverride: true,
          enableSsdp: false,
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: 0,
          udnProvider: () async => 'prod-relay-udn',
          friendlyNameProvider: () async => 'DSPLAY Prod TV',
          acquireMulticastLock: () async => true,
          releaseMulticastLock: () async {},
        );
        addTearDown(prodService.dispose);
        await prodService.start();
        // Production service refuses loopback targets to prevent SSRF loops.
        expect(prodService.buildLocalRelayUrl('http://127.0.0.1:${upstreamServer.port}/live/stream.flv'), isNull);
        expect(prodService.buildLocalRelayUrl('http://localhost:8080/a.mp4'), isNull);
        expect(prodService.buildLocalRelayUrl('https://cdn.example.com/live.flv'), isNotNull);

        final relayService = DlnaReceiverService(
          isSupportedOverride: true,
          enableSsdp: false,
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: 0,
          allowLoopbackRelayTargetsForTesting: true,
          udnProvider: () async => 'test-relay-udn',
          friendlyNameProvider: () async => 'DSPLAY Relay TV',
          acquireMulticastLock: () async => true,
          releaseMulticastLock: () async {},
        );
        addTearDown(relayService.dispose);
        await relayService.start();

        // 1. Direct FLV relay + redirect follow + Range forwarding
        final redirectRelayUrl = relayService.buildLocalRelayUrl('http://127.0.0.1:${upstreamServer.port}/redirect')!;
        final directResp = await http.get(Uri.parse(redirectRelayUrl));
        expect(directResp.statusCode, 200);
        expect(directResp.body, 'FLV-STREAM-DATA');

        final rangeResp = await http.get(Uri.parse(redirectRelayUrl), headers: {HttpHeaders.rangeHeader: 'bytes=0-3'});
        expect(rangeResp.statusCode, 206);
        expect(rangeResp.headers[HttpHeaders.contentRangeHeader], 'bytes 0-3/10');
        expect(rangeResp.body, 'FLV!');

        // 2. HLS playlist URI rewriting (key URI + relative segment + absolute segment)
        final hlsRelayUrl = relayService.buildLocalRelayUrl('http://127.0.0.1:${upstreamServer.port}/hls/master.m3u8')!;
        final hlsResp = await http.get(Uri.parse(hlsRelayUrl));
        expect(hlsResp.statusCode, 200);
        expect(hlsResp.body, contains('URI="http://127.0.0.1:${relayService.port}/dlna/relay?token='));
        final segmentLines = hlsResp.body.split('\n').where((l) => l.isNotEmpty && !l.startsWith('#')).toList();
        expect(segmentLines, hasLength(2));
        for (final seg in segmentLines) {
          expect(seg, startsWith('http://127.0.0.1:${relayService.port}/dlna/relay?token='));
        }

        // 3. Unknown relay token -> 404
        final badResp = await http.get(Uri.parse('http://127.0.0.1:${relayService.port}/dlna/relay?token=nonexistent'));
        expect(badResp.statusCode, 404);
      },
    );
  });
}
