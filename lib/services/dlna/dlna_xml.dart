import 'package:xml/xml.dart';

const String kDlnaMediaRendererDeviceType = 'urn:schemas-upnp-org:device:MediaRenderer:1';
const String kDlnaAvTransportServiceType = 'urn:schemas-upnp-org:service:AVTransport:1';
const String kDlnaRenderingControlServiceType = 'urn:schemas-upnp-org:service:RenderingControl:1';
const String kDlnaConnectionManagerServiceType = 'urn:schemas-upnp-org:service:ConnectionManager:1';

const String kDlnaAvTransportServiceId = 'urn:upnp-org:serviceId:AVTransport';
const String kDlnaRenderingControlServiceId = 'urn:upnp-org:serviceId:RenderingControl';
const String kDlnaConnectionManagerServiceId = 'urn:upnp-org:serviceId:ConnectionManager';

const String kDlnaSinkProtocolInfo =
    'http-get:*:video/mp4:*,'
    'http-get:*:video/x-flv:*,'
    'http-get:*:flv-application/octet-stream:*,'
    'http-get:*:application/vnd.apple.mpegurl:*,'
    'http-get:*:application/x-mpegURL:*,'
    'http-get:*:video/mp2t:*,'
    'http-get:*:video/x-matroska:*,'
    'http-get:*:video/webm:*,'
    'http-get:*:audio/mpeg:*,'
    'http-get:*:audio/mp4:*,'
    'http-get:*:audio/flac:*,'
    'http-get:*:video/*:*,'
    'http-get:*:audio/*:*,'
    'http-get:*:*:*';

/// Parsed media information received from a DLNA control point.
class DlnaMediaMetadata {
  final String uri;
  final String rawMetadata;
  final String? title;
  final String? artist;
  final String? albumArtUri;
  final String? protocolInfo;
  final bool isLiveHint;

  const DlnaMediaMetadata({
    required this.uri,
    this.rawMetadata = '',
    this.title,
    this.artist,
    this.albumArtUri,
    this.protocolInfo,
    this.isLiveHint = false,
  });

  String get displayTitle {
    final trimmed = title?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    final parsed = Uri.tryParse(uri);
    if (parsed != null) {
      for (final segment in parsed.pathSegments.reversed) {
        if (segment.isNotEmpty) {
          return Uri.decodeComponent(segment);
        }
      }
      if (parsed.host.isNotEmpty) return parsed.host;
    }
    return '投屏视频';
  }
}

/// Parsed SOAP request envelope.
class DlnaSoapRequest {
  final String actionName;
  final Map<String, String> arguments;

  const DlnaSoapRequest({required this.actionName, required this.arguments});
}

/// Parses a UPnP SOAP action request XML document.
DlnaSoapRequest parseSoapRequest(String body, {String? soapActionHeader}) {
  final document = XmlDocument.parse(body);
  final envelope = document.rootElement;

  XmlElement? bodyElement;
  for (final element in envelope.childElements) {
    if (element.name.local.toLowerCase() == 'body') {
      bodyElement = element;
      break;
    }
  }
  final actionElement = bodyElement?.childElements.firstOrNull;

  var actionName = _extractActionNameFromHeader(soapActionHeader);
  if ((actionName == null || actionName.isEmpty) && actionElement != null) {
    actionName = actionElement.name.local;
  }
  actionName ??= '';

  final arguments = <String, String>{};
  if (actionElement != null) {
    for (final child in actionElement.childElements) {
      arguments[child.name.local] = child.innerText;
    }
  }

  return DlnaSoapRequest(actionName: actionName, arguments: arguments);
}

String? _extractActionNameFromHeader(String? header) {
  if (header == null || header.isEmpty) return null;
  var value = header.trim();
  if (value.startsWith('"') && value.endsWith('"') && value.length >= 2) {
    value = value.substring(1, value.length - 1);
  }
  final hashIndex = value.lastIndexOf('#');
  if (hashIndex >= 0 && hashIndex + 1 < value.length) {
    return value.substring(hashIndex + 1).trim();
  }
  return null;
}

/// Parses DIDL-Lite metadata attached to `SetAVTransportURI`.
DlnaMediaMetadata parseDidlLiteMetadata({required String uri, required String rawMetadata}) {
  String? title;
  String? artist;
  String? albumArtUri;
  String? protocolInfo;

  final trimmed = rawMetadata.trim();
  if (trimmed.isNotEmpty && trimmed.contains('<')) {
    try {
      final doc = XmlDocument.parse(trimmed);
      for (final element in doc.descendants.whereType<XmlElement>()) {
        switch (element.name.local) {
          case 'title':
            final text = element.innerText.trim();
            if (title == null && text.isNotEmpty) title = text;
          case 'artist':
          case 'creator':
            final text = element.innerText.trim();
            if (artist == null && text.isNotEmpty) artist = text;
          case 'albumArtURI':
            final text = element.innerText.trim();
            if (albumArtUri == null && text.isNotEmpty) albumArtUri = text;
          case 'res':
            final attr = element.getAttribute('protocolInfo')?.trim();
            if (protocolInfo == null && attr != null && attr.isNotEmpty) {
              protocolInfo = attr;
            }
        }
      }
    } catch (_) {
      // Ignore malformed DIDL-Lite metadata from third-party apps; playback URL still works.
    }
  }

  final lowerPath = (Uri.tryParse(uri)?.path ?? uri).toLowerCase();
  final lowerProto = protocolInfo?.toLowerCase() ?? '';
  final isLiveHint = lowerPath.endsWith('.flv') || lowerProto.contains('flv');

  return DlnaMediaMetadata(
    uri: uri,
    rawMetadata: rawMetadata,
    title: title,
    artist: artist,
    albumArtUri: albumArtUri,
    protocolInfo: protocolInfo,
    isLiveHint: isLiveHint,
  );
}

/// Escapes special XML characters in text nodes and attribute values.
String escapeXml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

/// Formats [duration] as `HH:MM:SS` as required by UPnP AVTransport.
String formatDlnaDuration(Duration duration) {
  final totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

/// Parses UPnP `HH:MM:SS`, `HH:MM:SS.fff`, `MM:SS`, or numeric seconds into a [Duration].
Duration? parseDlnaDuration(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty || trimmed == 'NOT_IMPLEMENTED' || trimmed == 'END_OF_MEDIA') {
    return null;
  }

  final colonParts = trimmed.split(':');
  if (colonParts.length == 3) {
    final hours = int.tryParse(colonParts[0]);
    final minutes = int.tryParse(colonParts[1]);
    final secondsDouble = double.tryParse(colonParts[2]);
    if (hours == null || minutes == null || secondsDouble == null || !secondsDouble.isFinite) {
      return null;
    }
    if (hours < 0 || minutes < 0 || secondsDouble < 0) return null;
    final wholeSeconds = secondsDouble.floor();
    final millis = ((secondsDouble - wholeSeconds) * 1000).round();
    return Duration(hours: hours, minutes: minutes, seconds: wholeSeconds, milliseconds: millis);
  }
  if (colonParts.length == 2) {
    final minutes = int.tryParse(colonParts[0]);
    final secondsDouble = double.tryParse(colonParts[1]);
    if (minutes == null || secondsDouble == null || !secondsDouble.isFinite) {
      return null;
    }
    if (minutes < 0 || secondsDouble < 0) return null;
    final wholeSeconds = secondsDouble.floor();
    final millis = ((secondsDouble - wholeSeconds) * 1000).round();
    return Duration(minutes: minutes, seconds: wholeSeconds, milliseconds: millis);
  }

  final secondsOnly = double.tryParse(trimmed);
  if (secondsOnly != null && secondsOnly.isFinite && secondsOnly >= 0) {
    return Duration(milliseconds: (secondsOnly * 1000).round());
  }
  return null;
}

String buildDeviceDescriptionXml({
  required String udn,
  required String friendlyName,
  required String baseUrl,
  String manufacturer = 'TTPlay',
  String modelName = 'TTPlay Android TV',
}) {
  final normalizedBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
  return '''<?xml version="1.0" encoding="utf-8"?>
<root xmlns="urn:schemas-upnp-org:device-1-0" xmlns:dlna="urn:schemas-dlna-org:device-1-0">
  <specVersion>
    <major>1</major>
    <minor>0</minor>
  </specVersion>
  <URLBase>${escapeXml(normalizedBase)}/</URLBase>
  <device>
    <deviceType>$kDlnaMediaRendererDeviceType</deviceType>
    <dlna:X_DLNADOC xmlns:dlna="urn:schemas-dlna-org:device-1-0">DMR-1.50</dlna:X_DLNADOC>
    <friendlyName>${escapeXml(friendlyName)}</friendlyName>
    <manufacturer>${escapeXml(manufacturer)}</manufacturer>
    <manufacturerURL>https://github.com/ttainet/TTPlay</manufacturerURL>
    <modelDescription>TTPlay DLNA Digital Media Renderer</modelDescription>
    <modelName>${escapeXml(modelName)}</modelName>
    <modelNumber>1.0</modelNumber>
    <serialNumber>${escapeXml(udn)}</serialNumber>
    <UDN>uuid:${escapeXml(udn)}</UDN>
    <serviceList>
      <service>
        <serviceType>$kDlnaAvTransportServiceType</serviceType>
        <serviceId>$kDlnaAvTransportServiceId</serviceId>
        <SCPDURL>/dlna/avtransport.xml</SCPDURL>
        <controlURL>/dlna/avtransport/control</controlURL>
        <eventSubURL>/dlna/avtransport/event</eventSubURL>
      </service>
      <service>
        <serviceType>$kDlnaRenderingControlServiceType</serviceType>
        <serviceId>$kDlnaRenderingControlServiceId</serviceId>
        <SCPDURL>/dlna/rendering.xml</SCPDURL>
        <controlURL>/dlna/rendering/control</controlURL>
        <eventSubURL>/dlna/rendering/event</eventSubURL>
      </service>
      <service>
        <serviceType>$kDlnaConnectionManagerServiceType</serviceType>
        <serviceId>$kDlnaConnectionManagerServiceId</serviceId>
        <SCPDURL>/dlna/connmgr.xml</SCPDURL>
        <controlURL>/dlna/connmgr/control</controlURL>
        <eventSubURL>/dlna/connmgr/event</eventSubURL>
      </service>
    </serviceList>
  </device>
</root>''';
}

String buildAvTransportScpdXml() => '''<?xml version="1.0" encoding="utf-8"?>
<scpd xmlns="urn:schemas-upnp-org:service-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <actionList>
    <action>
      <name>SetAVTransportURI</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>CurrentURI</name><direction>in</direction><relatedStateVariable>AVTransportURI</relatedStateVariable></argument>
        <argument><name>CurrentURIMetaData</name><direction>in</direction><relatedStateVariable>AVTransportURIMetaData</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>SetNextAVTransportURI</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>NextURI</name><direction>in</direction><relatedStateVariable>NextAVTransportURI</relatedStateVariable></argument>
        <argument><name>NextURIMetaData</name><direction>in</direction><relatedStateVariable>NextAVTransportURIMetaData</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetMediaInfo</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>NrTracks</name><direction>out</direction><relatedStateVariable>NumberOfTracks</relatedStateVariable></argument>
        <argument><name>MediaDuration</name><direction>out</direction><relatedStateVariable>CurrentMediaDuration</relatedStateVariable></argument>
        <argument><name>CurrentURI</name><direction>out</direction><relatedStateVariable>AVTransportURI</relatedStateVariable></argument>
        <argument><name>CurrentURIMetaData</name><direction>out</direction><relatedStateVariable>AVTransportURIMetaData</relatedStateVariable></argument>
        <argument><name>NextURI</name><direction>out</direction><relatedStateVariable>NextAVTransportURI</relatedStateVariable></argument>
        <argument><name>NextURIMetaData</name><direction>out</direction><relatedStateVariable>NextAVTransportURIMetaData</relatedStateVariable></argument>
        <argument><name>PlayMedium</name><direction>out</direction><relatedStateVariable>PlaybackStorageMedium</relatedStateVariable></argument>
        <argument><name>RecordMedium</name><direction>out</direction><relatedStateVariable>RecordStorageMedium</relatedStateVariable></argument>
        <argument><name>WriteStatus</name><direction>out</direction><relatedStateVariable>RecordMediumWriteStatus</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetTransportInfo</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>CurrentTransportState</name><direction>out</direction><relatedStateVariable>TransportState</relatedStateVariable></argument>
        <argument><name>CurrentTransportStatus</name><direction>out</direction><relatedStateVariable>TransportStatus</relatedStateVariable></argument>
        <argument><name>CurrentSpeed</name><direction>out</direction><relatedStateVariable>TransportPlaySpeed</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetPositionInfo</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Track</name><direction>out</direction><relatedStateVariable>CurrentTrack</relatedStateVariable></argument>
        <argument><name>TrackDuration</name><direction>out</direction><relatedStateVariable>CurrentTrackDuration</relatedStateVariable></argument>
        <argument><name>TrackMetaData</name><direction>out</direction><relatedStateVariable>CurrentTrackMetaData</relatedStateVariable></argument>
        <argument><name>TrackURI</name><direction>out</direction><relatedStateVariable>CurrentTrackURI</relatedStateVariable></argument>
        <argument><name>RelTime</name><direction>out</direction><relatedStateVariable>RelativeTimePosition</relatedStateVariable></argument>
        <argument><name>AbsTime</name><direction>out</direction><relatedStateVariable>AbsoluteTimePosition</relatedStateVariable></argument>
        <argument><name>RelCount</name><direction>out</direction><relatedStateVariable>RelativeCounterPosition</relatedStateVariable></argument>
        <argument><name>AbsCount</name><direction>out</direction><relatedStateVariable>AbsoluteCounterPosition</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetDeviceCapabilities</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>PlayMedia</name><direction>out</direction><relatedStateVariable>PossiblePlaybackStorageMedia</relatedStateVariable></argument>
        <argument><name>RecMedia</name><direction>out</direction><relatedStateVariable>PossibleRecordStorageMedia</relatedStateVariable></argument>
        <argument><name>RecQualityModes</name><direction>out</direction><relatedStateVariable>PossibleRecordQualityModes</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetTransportSettings</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>PlayMode</name><direction>out</direction><relatedStateVariable>CurrentPlayMode</relatedStateVariable></argument>
        <argument><name>RecQualityMode</name><direction>out</direction><relatedStateVariable>CurrentRecordQualityMode</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetCurrentTransportActions</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Actions</name><direction>out</direction><relatedStateVariable>CurrentTransportActions</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>Play</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Speed</name><direction>in</direction><relatedStateVariable>TransportPlaySpeed</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>Pause</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>Stop</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>Seek</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Unit</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_SeekMode</relatedStateVariable></argument>
        <argument><name>Target</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_SeekTarget</relatedStateVariable></argument>
      </argumentList>
    </action>
  </actionList>
  <serviceStateTable>
    <stateVariable sendEvents="no"><name>TransportState</name><dataType>string</dataType><allowedValueList><allowedValue>STOPPED</allowedValue><allowedValue>PLAYING</allowedValue><allowedValue>TRANSITIONING</allowedValue><allowedValue>PAUSED_PLAYBACK</allowedValue><allowedValue>NO_MEDIA_PRESENT</allowedValue></allowedValueList></stateVariable>
    <stateVariable sendEvents="no"><name>TransportStatus</name><dataType>string</dataType><allowedValueList><allowedValue>OK</allowedValue><allowedValue>ERROR_OCCURRED</allowedValue></allowedValueList></stateVariable>
    <stateVariable sendEvents="no"><name>PlaybackStorageMedium</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RecordStorageMedium</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PossiblePlaybackStorageMedia</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PossibleRecordStorageMedia</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentPlayMode</name><dataType>string</dataType><defaultValue>NORMAL</defaultValue></stateVariable>
    <stateVariable sendEvents="no"><name>TransportPlaySpeed</name><dataType>string</dataType><defaultValue>1</defaultValue></stateVariable>
    <stateVariable sendEvents="no"><name>RecordMediumWriteStatus</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentRecordQualityMode</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>PossibleRecordQualityModes</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>NumberOfTracks</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrack</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrackDuration</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentMediaDuration</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrackMetaData</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTrackURI</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AVTransportURI</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AVTransportURIMetaData</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>NextAVTransportURI</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>NextAVTransportURIMetaData</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RelativeTimePosition</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AbsoluteTimePosition</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>RelativeCounterPosition</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>AbsoluteCounterPosition</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>CurrentTransportActions</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>LastChange</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_SeekMode</name><dataType>string</dataType><allowedValueList><allowedValue>REL_TIME</allowedValue><allowedValue>ABS_TIME</allowedValue></allowedValueList></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_SeekTarget</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_InstanceID</name><dataType>ui4</dataType></stateVariable>
  </serviceStateTable>
</scpd>''';

String buildRenderingControlScpdXml() => '''<?xml version="1.0" encoding="utf-8"?>
<scpd xmlns="urn:schemas-upnp-org:service-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <actionList>
    <action>
      <name>ListPresets</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>CurrentPresetNameList</name><direction>out</direction><relatedStateVariable>PresetNameList</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>SelectPreset</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>PresetName</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_PresetName</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetMute</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
        <argument><name>CurrentMute</name><direction>out</direction><relatedStateVariable>Mute</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>SetMute</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
        <argument><name>DesiredMute</name><direction>in</direction><relatedStateVariable>Mute</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetVolume</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
        <argument><name>CurrentVolume</name><direction>out</direction><relatedStateVariable>Volume</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>SetVolume</name>
      <argumentList>
        <argument><name>InstanceID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_InstanceID</relatedStateVariable></argument>
        <argument><name>Channel</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_Channel</relatedStateVariable></argument>
        <argument><name>DesiredVolume</name><direction>in</direction><relatedStateVariable>Volume</relatedStateVariable></argument>
      </argumentList>
    </action>
  </actionList>
  <serviceStateTable>
    <stateVariable sendEvents="no"><name>PresetNameList</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>LastChange</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>Mute</name><dataType>boolean</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>Volume</name><dataType>ui2</dataType><allowedValueRange><minimum>0</minimum><maximum>100</maximum><step>1</step></allowedValueRange></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_Channel</name><dataType>string</dataType><allowedValueList><allowedValue>Master</allowedValue></allowedValueList></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_InstanceID</name><dataType>ui4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_PresetName</name><dataType>string</dataType></stateVariable>
  </serviceStateTable>
</scpd>''';

String buildConnectionManagerScpdXml() => '''<?xml version="1.0" encoding="utf-8"?>
<scpd xmlns="urn:schemas-upnp-org:service-1-0">
  <specVersion><major>1</major><minor>0</minor></specVersion>
  <actionList>
    <action>
      <name>GetProtocolInfo</name>
      <argumentList>
        <argument><name>Source</name><direction>out</direction><relatedStateVariable>SourceProtocolInfo</relatedStateVariable></argument>
        <argument><name>Sink</name><direction>out</direction><relatedStateVariable>SinkProtocolInfo</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetCurrentConnectionIDs</name>
      <argumentList>
        <argument><name>ConnectionIDs</name><direction>out</direction><relatedStateVariable>CurrentConnectionIDs</relatedStateVariable></argument>
      </argumentList>
    </action>
    <action>
      <name>GetCurrentConnectionInfo</name>
      <argumentList>
        <argument><name>ConnectionID</name><direction>in</direction><relatedStateVariable>A_ARG_TYPE_ConnectionID</relatedStateVariable></argument>
        <argument><name>RcsID</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_RcsID</relatedStateVariable></argument>
        <argument><name>AVTransportID</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_AVTransportID</relatedStateVariable></argument>
        <argument><name>ProtocolInfo</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ProtocolInfo</relatedStateVariable></argument>
        <argument><name>PeerConnectionManager</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ConnectionManager</relatedStateVariable></argument>
        <argument><name>PeerConnectionID</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ConnectionID</relatedStateVariable></argument>
        <argument><name>Direction</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_Direction</relatedStateVariable></argument>
        <argument><name>Status</name><direction>out</direction><relatedStateVariable>A_ARG_TYPE_ConnectionStatus</relatedStateVariable></argument>
      </argumentList>
    </action>
  </actionList>
  <serviceStateTable>
    <stateVariable sendEvents="yes"><name>SourceProtocolInfo</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>SinkProtocolInfo</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="yes"><name>CurrentConnectionIDs</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ConnectionStatus</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ConnectionManager</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_Direction</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ProtocolInfo</name><dataType>string</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_ConnectionID</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_AVTransportID</name><dataType>i4</dataType></stateVariable>
    <stateVariable sendEvents="no"><name>A_ARG_TYPE_RcsID</name><dataType>i4</dataType></stateVariable>
  </serviceStateTable>
</scpd>''';

String buildSoapResponseXml({
  required String serviceType,
  required String actionName,
  Map<String, String> arguments = const {},
}) {
  final argsXml = StringBuffer();
  for (final entry in arguments.entries) {
    argsXml.write('<${entry.key}>${escapeXml(entry.value)}</${entry.key}>');
  }
  return '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
  <s:Body>
    <u:${actionName}Response xmlns:u="${escapeXml(serviceType)}">$argsXml</u:${actionName}Response>
  </s:Body>
</s:Envelope>''';
}

String buildSoapFaultXml({required int errorCode, required String errorDescription}) {
  return '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
  <s:Body>
    <s:Fault>
      <faultcode>s:Client</faultcode>
      <faultstring>UPnPError</faultstring>
      <detail>
        <UPnPError xmlns="urn:schemas-upnp-org:control-1-0">
          <errorCode>$errorCode</errorCode>
          <errorDescription>${escapeXml(errorDescription)}</errorDescription>
        </UPnPError>
      </detail>
    </s:Fault>
  </s:Body>
</s:Envelope>''';
}

String buildAvTransportLastChangeXml({
  required String transportState,
  required String currentUri,
  required String currentMetadata,
  required Duration duration,
}) {
  final durationText = formatDlnaDuration(duration);
  final innerEvent =
      '<Event xmlns="urn:schemas-upnp-org:metadata-1-0/AVT/">'
      '<InstanceID val="0">'
      '<TransportState val="${escapeXml(transportState)}"/>'
      '<TransportStatus val="OK"/>'
      '<CurrentTrackDuration val="$durationText"/>'
      '<CurrentMediaDuration val="$durationText"/>'
      '<AVTransportURI val="${escapeXml(currentUri)}"/>'
      '<AVTransportURIMetaData val="${escapeXml(currentMetadata)}"/>'
      '<CurrentTrackURI val="${escapeXml(currentUri)}"/>'
      '<CurrentTrackMetaData val="${escapeXml(currentMetadata)}"/>'
      '</InstanceID>'
      '</Event>';
  return '''<?xml version="1.0" encoding="utf-8"?>
<e:propertyset xmlns:e="urn:schemas-upnp-org:event-1-0">
  <e:property>
    <LastChange>${escapeXml(innerEvent)}</LastChange>
  </e:property>
</e:propertyset>''';
}

String buildRenderingControlLastChangeXml({required int volume, required bool muted}) {
  final clampedVolume = volume.clamp(0, 100);
  final muteVal = muted ? '1' : '0';
  final innerEvent =
      '<Event xmlns="urn:schemas-upnp-org:metadata-1-0/RCS/">'
      '<InstanceID val="0">'
      '<Volume channel="Master" val="$clampedVolume"/>'
      '<Mute channel="Master" val="$muteVal"/>'
      '</InstanceID>'
      '</Event>';
  return '''<?xml version="1.0" encoding="utf-8"?>
<e:propertyset xmlns:e="urn:schemas-upnp-org:event-1-0">
  <e:property>
    <LastChange>${escapeXml(innerEvent)}</LastChange>
  </e:property>
</e:propertyset>''';
}
