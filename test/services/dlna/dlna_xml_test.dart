import 'package:flutter_test/flutter_test.dart';
import 'package:ttplay/services/dlna/dlna_xml.dart';
import 'package:xml/xml.dart';

void main() {
  group('dlna_xml SOAP & DIDL-Lite parsing', () {
    test('decodes &amp;-encoded signed Douyu/Bilibili URLs and DIDL-Lite title', () {
      const soapBody = '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
  <s:Body>
    <u:SetAVTransportURI xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">
      <InstanceID>0</InstanceID>
      <CurrentURI>https://hdltctwk.douyucdn2.cn/live/12345.flv?wsAuth=abc&amp;token=xyz&amp;expire=1700000</CurrentURI>
      <CurrentURIMetaData>&lt;DIDL-Lite xmlns=&quot;urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/&quot; xmlns:dc=&quot;http://purl.org/dc/elements/1.1/&quot; xmlns:upnp=&quot;urn:schemas-upnp-org:metadata-1-0/upnp/&quot;&gt;&lt;item id=&quot;1&quot;&gt;&lt;dc:title&gt;斗鱼直播间 &amp;amp; 英雄联盟&lt;/dc:title&gt;&lt;upnp:albumArtURI&gt;https://img.example.com/cover.jpg&lt;/upnp:albumArtURI&gt;&lt;res protocolInfo=&quot;http-get:*:video/x-flv:*&quot;&gt;https://hdltctwk.douyucdn2.cn/live/12345.flv?wsAuth=abc&amp;amp;token=xyz&lt;/res&gt;&lt;/item&gt;&lt;/DIDL-Lite&gt;</CurrentURIMetaData>
    </u:SetAVTransportURI>
  </s:Body>
</s:Envelope>''';

      final parsed = parseSoapRequest(
        soapBody,
        soapActionHeader: '"urn:schemas-upnp-org:service:AVTransport:1#SetAVTransportURI"',
      );
      expect(parsed.actionName, 'SetAVTransportURI');
      expect(
        parsed.arguments['CurrentURI'],
        'https://hdltctwk.douyucdn2.cn/live/12345.flv?wsAuth=abc&token=xyz&expire=1700000',
      );

      final metadata = parseDidlLiteMetadata(
        uri: parsed.arguments['CurrentURI']!,
        rawMetadata: parsed.arguments['CurrentURIMetaData']!,
      );
      expect(metadata.title, '斗鱼直播间 & 英雄联盟');
      expect(metadata.albumArtUri, 'https://img.example.com/cover.jpg');
      expect(metadata.protocolInfo, 'http-get:*:video/x-flv:*');
      expect(metadata.isLiveHint, isTrue);
      expect(metadata.displayTitle, '斗鱼直播间 & 英雄联盟');
    });

    test('falls back cleanly when DIDL-Lite metadata is empty or malformed', () {
      final meta = parseDidlLiteMetadata(
        uri: 'https://cdn.example.com/videos/movie_1080p.mp4?auth=1',
        rawMetadata: '<broken-xml',
      );
      expect(meta.title, isNull);
      expect(meta.isLiveHint, isFalse);
      expect(meta.displayTitle, 'movie_1080p.mp4');
    });
  });

  group('dlna_xml durations', () {
    test('formats durations as HH:MM:SS and clamps negatives', () {
      expect(formatDlnaDuration(Duration.zero), '00:00:00');
      expect(formatDlnaDuration(const Duration(seconds: -5)), '00:00:00');
      expect(formatDlnaDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '01:02:03');
      expect(formatDlnaDuration(const Duration(hours: 12, minutes: 34, seconds: 56)), '12:34:56');
    });

    test('parses HH:MM:SS, fractional seconds, MM:SS, and invalid inputs', () {
      expect(parseDlnaDuration('01:02:03'), const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(parseDlnaDuration('00:05:10.500'), const Duration(minutes: 5, seconds: 10, milliseconds: 500));
      expect(parseDlnaDuration('03:45'), const Duration(minutes: 3, seconds: 45));
      expect(parseDlnaDuration('90'), const Duration(seconds: 90));
      expect(parseDlnaDuration('NOT_IMPLEMENTED'), isNull);
      expect(parseDlnaDuration(''), isNull);
    });
  });

  group('dlna_xml generated XML documents', () {
    test('builds well-formed device description, SCPDs, SOAP responses, faults, and LastChange events', () {
      final deviceXml = buildDeviceDescriptionXml(
        udn: '11111111-2222-3333-4444-555555555555',
        friendlyName: 'TTPlay (客厅电视 & Soundbar)',
        baseUrl: 'http://192.168.1.50:49152',
      );
      final parsedDevice = XmlDocument.parse(deviceXml);
      expect(parsedDevice.findAllElements('friendlyName').single.innerText, 'TTPlay (客厅电视 & Soundbar)');
      expect(parsedDevice.findAllElements('UDN').single.innerText, 'uuid:11111111-2222-3333-4444-555555555555');

      expect(() => XmlDocument.parse(buildAvTransportScpdXml()), returnsNormally);
      expect(() => XmlDocument.parse(buildRenderingControlScpdXml()), returnsNormally);
      expect(() => XmlDocument.parse(buildConnectionManagerScpdXml()), returnsNormally);

      final soapOk = buildSoapResponseXml(
        serviceType: kDlnaAvTransportServiceType,
        actionName: 'GetTransportInfo',
        arguments: {'CurrentTransportState': 'PLAYING', 'CurrentTransportStatus': 'OK', 'CurrentSpeed': '1'},
      );
      final parsedOk = XmlDocument.parse(soapOk);
      expect(parsedOk.findAllElements('CurrentTransportState').single.innerText, 'PLAYING');

      final fault = buildSoapFaultXml(errorCode: 401, errorDescription: 'Invalid Action');
      final parsedFault = XmlDocument.parse(fault);
      expect(parsedFault.findAllElements('errorCode').single.innerText, '401');

      final avEvent = buildAvTransportLastChangeXml(
        transportState: 'PLAYING',
        currentUri: 'https://example.com/play?a=1&b=2',
        currentMetadata: '<DIDL-Lite/>',
        duration: const Duration(minutes: 15),
      );
      final parsedAvEvent = XmlDocument.parse(avEvent);
      final innerAv = parsedAvEvent.findAllElements('LastChange').single.innerText;
      expect(XmlDocument.parse(innerAv).findAllElements('TransportState').single.getAttribute('val'), 'PLAYING');

      final rcEvent = buildRenderingControlLastChangeXml(volume: 65, muted: true);
      final parsedRcEvent = XmlDocument.parse(rcEvent);
      final innerRc = parsedRcEvent.findAllElements('LastChange').single.innerText;
      expect(XmlDocument.parse(innerRc).findAllElements('Mute').single.getAttribute('val'), '1');
    });
  });
}
