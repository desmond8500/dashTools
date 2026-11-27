import 'dart:io';
import 'dart:math';

import 'package:xml/xml.dart';

import 'models.dart';
import 'udp_util.dart';

/// Découverte ONVIF WS-Discovery (UDP 3702).
///
/// En multicast (239.255.255.250) sur le réseau local, ou en unicast vers une
/// IP précise : c'est ce mode unicast que [RangeScanner] utilise pour
/// identifier des caméras ONVIF situées sur un autre sous-réseau.
class WsDiscovery {
  WsDiscovery({
    this.timeout = const Duration(seconds: 3),
    List<(InternetAddress, int)>? targets,
  }) : targets = targets ?? [(multicastGroup, port)];

  static final multicastGroup = InternetAddress('239.255.255.250');
  static const port = 3702;

  final Duration timeout;
  final List<(InternetAddress, int)> targets;

  Stream<DiscoveredCamera> discover() async* {
    final seen = <String>{};
    await for (final (addr, text) in udpProbe(
      payload: buildProbe(_uuid()),
      targets: targets,
      timeout: timeout,
      multicastGroup: targets.any((t) => t.$1.isMulticast) ? multicastGroup : null,
    )) {
      for (final cam in parseResponse(text, fallbackIp: addr.address)) {
        if (seen.add(cam.key)) yield cam;
      }
    }
  }

  /// Sonde unicast d'une seule adresse ; `null` si pas de réponse ONVIF.
  static Future<DiscoveredCamera?> probeHost(String ip,
      {Duration timeout = const Duration(milliseconds: 1500), int port = WsDiscovery.port}) async {
    final d = WsDiscovery(timeout: timeout, targets: [(InternetAddress(ip), port)]);
    try {
      return await d.discover().first;
    } on StateError {
      return null;
    } on SocketException {
      return null;
    }
  }

  static String buildProbe(String uuid) => '''<?xml version="1.0" encoding="UTF-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
<s:Header><a:Action s:mustUnderstand="1">http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</a:Action><a:MessageID>uuid:$uuid</a:MessageID><a:ReplyTo><a:Address>http://schemas.xmlsoap.org/ws/2004/08/addressing/role/anonymous</a:Address></a:ReplyTo><a:To s:mustUnderstand="1">urn:schemas-xmlsoap-org:ws:2005:04:discovery</a:To></s:Header>
<s:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></s:Body>
</s:Envelope>''';

  /// Analyse un `ProbeMatches` SOAP et retourne les appareils annoncés.
  static List<DiscoveredCamera> parseResponse(String text, {String? fallbackIp}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text.trim());
    } on XmlException {
      return const [];
    }
    final result = <DiscoveredCamera>[];
    for (final match in doc.descendantElements.where((e) => e.localName == 'ProbeMatch')) {
      String? child(String name) =>
          match.descendantElements.where((e) => e.localName == name).firstOrNull?.innerText.trim();
      final xaddrs = (child('XAddrs') ?? '').split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
      final scopes = (child('Scopes') ?? '').split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
      final info = parseScopes(scopes);
      String? ip;
      for (final x in xaddrs) {
        final host = Uri.tryParse(x)?.host;
        if (host != null && InternetAddress.tryParse(host)?.type == InternetAddressType.IPv4) {
          ip = host;
          break;
        }
      }
      ip ??= fallbackIp;
      if (ip == null) continue;
      final xUri = xaddrs.map(Uri.tryParse).whereType<Uri>().where((u) => u.host == ip).firstOrNull;
      var vendor = Vendor.fromText('${info['name']} ${info['hardware']} ${info['mfr']}');
      if (vendor == Vendor.unknown) vendor = Vendor.onvifGeneric;
      result.add(DiscoveredCamera(
        ip: ip,
        vendor: vendor,
        model: info['hardware'],
        name: info['name'],
        mac: info['mac'],
        httpPort: xUri == null ? null : (xUri.scheme == 'http' ? xUri.port : null),
        httpsPort: xUri == null ? null : (xUri.scheme == 'https' ? xUri.port : null),
        onvifXAddrs: xaddrs,
        sources: {DiscoverySource.wsDiscovery},
        protocols: {ManagementProtocol.onvif},
        evidence: {'onvif.scopes': scopes.join(' ')},
      ));
    }
    return result;
  }

  /// Extrait nom, matériel, fabricant et MAC des scopes `onvif://www.onvif.org/...`.
  static Map<String, String> parseScopes(List<String> scopes) {
    final out = <String, String>{};
    for (final s in scopes) {
      const prefix = 'onvif://www.onvif.org/';
      if (!s.toLowerCase().startsWith(prefix)) continue;
      final rest = s.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash < 0) continue;
      final key = rest.substring(0, slash).toLowerCase();
      final value = Uri.decodeComponent(rest.substring(slash + 1));
      switch (key) {
        case 'name':
          out['name'] = value;
        case 'hardware':
          out['hardware'] = value;
        case 'mac':
          out['mac'] = value;
        case 'manufacturer' || 'mfr':
          out['mfr'] = value;
      }
    }
    return out;
  }

  static String _uuid() {
    final r = Random.secure();
    String hex(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-${hex(4)}-${hex(12)}';
  }
}
