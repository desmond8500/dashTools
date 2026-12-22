import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'models.dart';
import 'udp_util.dart';

/// Découverte Dahua « DHDiscover » (UDP 37810), le protocole de ConfigTool.
///
/// Une trame est un en-tête binaire de 32 octets (`DHIP`) suivi d'un JSON. La
/// recherche part en multicast (239.255.255.251) et en broadcast : elle voit
/// les appareils Dahua et Imou du réseau local, même non initialisés. Une
/// sonde unicast ([probeHost]) sert au scan de plage pour lire le modèle.
class DahuaDiscovery {
  DahuaDiscovery({
    this.timeout = const Duration(seconds: 3),
    List<(InternetAddress, int)>? targets,
  }) : targets = targets ?? [(multicastGroup, port), (InternetAddress('255.255.255.255'), port)];

  static final multicastGroup = InternetAddress('239.255.255.251');
  static const port = 37810;
  static const _headerLength = 32;

  final Duration timeout;
  final List<(InternetAddress, int)> targets;

  Stream<DiscoveredCamera> discover() async* {
    final seen = <String>{};
    // Port éphémère : `uni: 1` demande une réponse directe à l'émetteur.
    await for (final (addr, data) in udpProbeBytes(payload: buildProbe(), targets: targets, timeout: timeout)) {
      final cam = parseResponse(data, fallbackIp: addr.address);
      if (cam != null && seen.add(cam.key)) yield cam;
    }
  }

  /// Sonde unicast d'une seule adresse ; `null` sans réponse.
  static Future<DiscoveredCamera?> probeHost(String ip,
      {Duration timeout = const Duration(milliseconds: 1200), int port = DahuaDiscovery.port}) async {
    try {
      return await DahuaDiscovery(timeout: timeout, targets: [(InternetAddress(ip), port)]).discover().first;
    } on StateError {
      return null;
    } on SocketException {
      return null;
    }
  }

  static Uint8List buildProbe() => encodeFrame({
        'method': 'DHDiscover.search',
        'params': {'mac': '', 'uni': 1},
      });

  /// En-tête DHIP : taille (0x20), « DHIP », puis longueur du JSON (petit-boutiste) aux octets 16 et 24.
  static Uint8List encodeFrame(Map<String, Object?> json) {
    final body = utf8.encode(jsonEncode(json));
    final header = ByteData(_headerLength)
      ..setUint32(0, _headerLength, Endian.little)
      ..setUint32(4, 0x44484950)
      ..setUint32(16, body.length, Endian.little)
      ..setUint32(24, body.length, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...body]);
  }

  /// JSON d'une trame DHIP, ou `null` si ce n'en est pas une.
  static Map<String, Object?>? decodeFrame(List<int> data) {
    if (data.length <= _headerLength || ascii.decode(data.sublist(4, 8), allowInvalid: true) != 'DHIP') return null;
    final text = utf8.decode(data.sublist(_headerLength), allowMalformed: true);
    final end = text.lastIndexOf('}');
    if (end < 0) return null;
    try {
      final json = jsonDecode(text.substring(0, end + 1));
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  static DiscoveredCamera? parseResponse(List<int> data, {String? fallbackIp}) {
    final json = decodeFrame(data);
    final params = json?['params'];
    final info = params is Map ? params['deviceInfo'] : null;
    if (json == null || info is! Map) return null;
    String? s(Object? v) {
      final t = v?.toString().trim();
      return t == null || t.isEmpty ? null : t;
    }

    int? n(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
    final v4 = info['IPv4Address'];
    String? net(String key) => v4 is Map ? s(v4[key]) : null;

    final ip = net('IPAddress') ?? fallbackIp;
    if (ip == null) return null;
    final model = s(info['DetailType']) ?? s(info['DeviceType']);
    var vendor = Vendor.fromText('${info['Vendor']} $model ${info['DeviceType']}');
    if (vendor == Vendor.unknown) vendor = Vendor.dahua; // DHDiscover = Dahua ou OEM
    final init = n(info['Init']);
    return DiscoveredCamera(
      ip: ip,
      vendor: vendor,
      model: model,
      serialNumber: s(info['SerialNo']),
      mac: s(json['mac']),
      firmware: s(info['Version']),
      name: s(info['MachineName']),
      subnetMask: net('SubnetMask'),
      gateway: net('DefaultGateway'),
      dhcp: v4 is Map && v4['DhcpEnable'] is bool ? v4['DhcpEnable'] as bool : null,
      // Bits 0-1 : 1 = à initialiser, 2 = initialisée, 0 = firmware sans initialisation.
      activated: init == null ? null : init & 3 != 1,
      httpPort: n(info['HttpPort']),
      sdkPort: n(info['Port']),
      sources: {DiscoverySource.dahua},
      protocols: {ManagementProtocol.dahuaCgi},
      evidence: {'dahua.vendor': ?s(info['Vendor'])},
    );
  }
}
