import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:dsplay/storage/smb_lan_discovery.dart';

/// A name-status response as Samba/Windows send it.
Uint8List _nbstatResponse({required String name, required String address}) {
  final bytes = <int>[];
  void u16(int value) => bytes.addAll([value >> 8 & 0xFF, value & 0xFF]);

  u16(0x2025); // transaction id
  u16(0x8400); // response, authoritative
  u16(1); // questions
  u16(1); // answers
  u16(0); // authority
  u16(0); // additional
  bytes.addAll([0x20, ...'CK'.codeUnits, for (var i = 0; i < 15; i++) ...'CA'.codeUnits, 0x00]);
  u16(0x21); // NBSTAT
  u16(1); // IN
  bytes.addAll([0xC0, 0x0C]); // answer name: pointer to the question name
  u16(0x0020); // NB
  u16(1); // IN
  u16(0); // ttl
  u16(0);
  final record = <int>[];
  record.add(2); // names below
  final computer = name.padRight(16);
  record.addAll(computer.codeUnits.take(16));
  record.addAll([0x00, 0x00]); // unique workstation
  final group = 'WORKGROUP'.padRight(16);
  record.addAll(group.codeUnits.take(16));
  record.addAll([0x84, 0x00]); // group
  record.addAll([0x00, 0x11, 0x22, 0x33, 0x44, 0x55]); // adapter
  record.addAll(address.split('.').map(int.parse));
  u16(record.length);
  bytes.addAll(record);
  return Uint8List.fromList(bytes);
}

void main() {
  test('a name-status response yields the computer name and address', () {
    final found = <String, SmbLanDevice>{};
    SmbLanDiscovery.parseNbstatResponse(_nbstatResponse(name: 'NAS', address: '192.168.1.10'), found);

    expect(found.keys, ['192.168.1.10']);
    expect(found['192.168.1.10']!.name, 'NAS');
    expect(found['192.168.1.10']!.label, 'NAS');
  });

  test('a group entry never becomes the device name', () {
    final found = <String, SmbLanDevice>{};
    final response = _nbstatResponse(name: '', address: '10.0.0.9');
    SmbLanDiscovery.parseNbstatResponse(response, found);

    expect(found['10.0.0.9']!.name, isNull);
    expect(found['10.0.0.9']!.label, '10.0.0.9');
  });

  test('a truncated packet is ignored', () {
    final found = <String, SmbLanDevice>{};
    SmbLanDiscovery.parseNbstatResponse(Uint8List.fromList([1, 2, 3]), found);
    expect(found, isEmpty);
  });
}
