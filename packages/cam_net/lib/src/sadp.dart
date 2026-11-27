import 'dart:io';
import 'dart:math';

import 'package:xml/xml.dart';

import 'models.dart';
import 'udp_util.dart';

/// Découverte Hikvision SADP (Search Active Devices Protocol), version XML/UDP.
///
/// Fonctionne uniquement dans le domaine de broadcast local : le multicast
/// 239.255.255.250:37020 ne traverse pas les routeurs. Voit aussi les caméras
/// non activées et celles dont l'IP n'est pas dans notre sous-réseau, ainsi
/// que de nombreuses caméras Honeywell (gammes OEM Hikvision).
class SadpDiscovery {
  SadpDiscovery({
    this.timeout = const Duration(seconds: 3),
    List<(InternetAddress, int)>? targets,
    this.bindPort = port,
  }) : targets = targets ?? [(multicastGroup, port)];

  static final multicastGroup = InternetAddress('239.255.255.250');
  static const port = 37020;

  final Duration timeout;
  final List<(InternetAddress, int)> targets;
  final int bindPort;

  Stream<DiscoveredCamera> discover() async* {
    final probe = buildProbe(_uuid());
    final seen = <String>{};
    await for (final (addr, text) in udpProbe(
      payload: probe,
      targets: targets,
      timeout: timeout,
      multicastGroup: targets.any((t) => t.$1.isMulticast) ? multicastGroup : null,
      bindPort: bindPort,
    )) {
      final cam = parseResponse(text, fallbackIp: addr.address);
      if (cam == null || !seen.add(cam.key)) continue;
      yield cam;
    }
  }

  static String buildProbe(String uuid) =>
      '<?xml version="1.0" encoding="utf-8"?>'
      '<Probe><Uuid>$uuid</Uuid><Types>inquiry</Types></Probe>';

  /// Analyse une réponse `ProbeMatch` SADP. Retourne `null` si ce n'en est pas une.
  static DiscoveredCamera? parseResponse(String text, {String? fallbackIp}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text.trim());
    } on XmlException {
      return null;
    }
    final root = doc.rootElement;
    if (root.localName != 'ProbeMatch') return null;
    String? v(String name) {
      final e = root.childElements.where((c) => c.localName == name).firstOrNull;
      final t = e?.innerText.trim();
      return t == null || t.isEmpty ? null : t;
    }

    final ip = v('IPv4Address') ?? fallbackIp;
    if (ip == null) return null;
    final model = v('DeviceDescription') ?? v('DeviceType');
    final sn = v('DeviceSN');
    final oem = v('OEMInfo') ?? v('Manufacturer');
    var vendor = Vendor.fromText('$oem $model $sn');
    if (vendor == Vendor.unknown) vendor = Vendor.hikvision; // SADP = Hikvision ou OEM
    return DiscoveredCamera(
      ip: ip,
      vendor: vendor,
      model: model,
      serialNumber: sn,
      mac: v('MAC'),
      firmware: [v('SoftwareVersion'), v('DSPVersion')].whereType<String>().join(' / '),
      subnetMask: v('IPv4SubnetMask'),
      gateway: v('IPv4Gateway'),
      dhcp: _bool(v('DHCP')),
      activated: _bool(v('Activated')),
      httpPort: int.tryParse(v('HttpPort') ?? ''),
      sdkPort: int.tryParse(v('CommandPort') ?? ''),
      sources: {DiscoverySource.sadp},
      protocols: {ManagementProtocol.isapi},
      evidence: {'sadp.deviceType': ?v('DeviceType')},
    );
  }

  static bool? _bool(String? s) => s == null ? null : s.toLowerCase() == 'true';

  static String _uuid() {
    final r = Random.secure();
    String hex(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-${hex(4)}-${hex(12)}'.toUpperCase();
  }
}
