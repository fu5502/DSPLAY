import 'package:dsplay/iptv/iptv_logo_resolver.dart';
import 'package:dsplay/iptv/iptv_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const logoBase = 'https://raw.githubusercontent.com/fanmingming/live/main/tv/';
  const packBase = 'https://raw.githubusercontent.com/akiralereal/iptv/main/logo-pack/';

  String? resolve(IptvChannel item) {
    final urls = IptvLogoResolver.candidates(item);
    return urls.isEmpty ? null : urls.first;
  }

  IptvChannel channel({required String name, String? tvgName, String? tvgId, String? logo}) {
    return IptvChannel(
      id: 'channel',
      sourceId: 'source',
      name: name,
      group: 'test',
      tvgName: tvgName,
      tvgId: tvgId,
      logo: logo,
      variants: const <IptvStreamVariant>[],
    );
  }

  group('IptvLogoResolver', () {
    test('keeps an explicit provider logo', () {
      final item = channel(name: 'CCTV1', logo: 'https://images.example.com/cctv1.png');

      expect(resolve(item), 'https://images.example.com/cctv1.png');
    });

    test('normalizes common CCTV names and backup suffixes', () {
      expect(resolve(channel(name: 'CCTV-1 综合', tvgName: 'CCTV-1 综合')), '${logoBase}CCTV1.png');
      expect(resolve(channel(name: 'CCTV13 备用1', tvgName: 'CCTV13 备用1')), '${logoBase}CCTV13.png');
    });

    test('uses the public logo library for Chinese channel names', () {
      final expected = '$logoBase${Uri.encodeComponent('湖北卫视')}.png';

      expect(resolve(channel(name: '湖北卫视 备用1')), expected);
      expect(resolve(channel(name: 'CHC 动作电影')), '$logoBase${Uri.encodeComponent('CHC动作电影')}.png');
    });

    test('falls back to the supplementary pack for sub-channels the wide library misses', () {
      expect(IptvLogoResolver.candidates(channel(name: '湖北综合')), [
        '$logoBase${Uri.encodeComponent('湖北综合')}.png',
        '$packBase${Uri.encodeComponent('湖北综合')}.png',
      ]);
    });

    test('keeps the provider logo ahead of both libraries', () {
      final item = channel(name: '湖北综合', logo: 'https://images.example.com/hb.png');

      expect(IptvLogoResolver.candidates(item).first, 'https://images.example.com/hb.png');
      expect(IptvLogoResolver.candidates(item), hasLength(3));
    });

    test('maps the retired CCTVNEWS name to CGTN', () {
      expect(resolve(channel(name: 'CCTVNEWS')), '${logoBase}CGTN.png');
    });

    test('ignores numeric EPG ids when choosing a logo candidate', () {
      expect(
        resolve(channel(name: '湖南卫视', tvgId: '1234')),
        '$logoBase${Uri.encodeComponent('湖南卫视')}.png',
      );
    });

    test('builds compact fallback labels', () {
      expect(IptvLogoResolver.fallbackLabel(channel(name: 'CCTV5+')), 'C5+');
      expect(IptvLogoResolver.fallbackLabel(channel(name: 'CETV1')), 'E1');
      expect(IptvLogoResolver.fallbackLabel(channel(name: '武汉新闻')), '武汉');
    });
  });
}
