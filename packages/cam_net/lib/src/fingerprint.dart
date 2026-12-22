import 'dart:async';
import 'dart:io';

import 'dahua_discovery.dart';
import 'hikvision_isapi.dart';
import 'http_auth.dart';
import 'models.dart';
import 'ws_discovery.dart';

/// Identifie la marque d'un hôte à partir de ses ports ouverts, de ses
/// réponses HTTP et d'une sonde ONVIF unicast.
class Fingerprinter {
  Fingerprinter({
    this.httpTimeout = const Duration(seconds: 3),
    this.onvifTimeout = const Duration(milliseconds: 1200),
    this.probeOnvif = true,
    this.httpPorts = const [80, 8080, 8081],
    this.httpsPorts = const [443, 8443],
    this.onvifPort = WsDiscovery.port,
    this.dahuaPort = DahuaDiscovery.port,
  });

  final int onvifPort;
  final int dahuaPort;

  final Duration httpTimeout;
  final Duration onvifTimeout;
  final bool probeOnvif;

  final List<int> httpPorts;
  final List<int> httpsPorts;

  /// Retourne `null` si rien n'indique une caméra / un enregistreur.
  Future<DiscoveredCamera?> identify(String ip, Set<int> openPorts, {bool includeUnknown = false}) async {
    final cam = DiscoveredCamera(ip: ip, sources: {DiscoverySource.rangeScan});
    final hints = StringBuffer();
    var cameraLike = false;

    if (openPorts.contains(8000)) {
      cam.sdkPort = 8000;
      cam.evidence['port.8000'] = 'port SDK Hikvision ouvert';
    }
    if (openPorts.contains(37777)) {
      cam.sdkPort ??= 37777;
      cam.evidence['port.37777'] = 'port SDK Dahua ouvert';
    }
    if (openPorts.contains(554)) cam.rtspPort = 554;

    final onvifFuture = probeOnvif
        ? WsDiscovery.probeHost(ip, timeout: onvifTimeout, port: onvifPort)
        : Future<DiscoveredCamera?>.value(null);

    final web = <Uri>[
      for (final p in httpPorts.where(openPorts.contains)) Uri(scheme: 'http', host: ip, port: p),
      for (final p in httpsPorts.where(openPorts.contains)) Uri(scheme: 'https', host: ip, port: p),
    ];
    for (final base in web) {
      final client = CameraHttpClient(baseUri: base, timeout: httpTimeout);
      try {
        final isapi = await client.get('/ISAPI/System/deviceInfo');
        final server = isapi.headers.value(HttpHeaders.serverHeader);
        if (server != null) {
          cam.evidence['http.server'] = server;
          hints.write(' $server');
        }
        final auth = isapi.headers['www-authenticate']?.join(' ') ?? '';
        if (isapi.statusCode == 401 && !_isDahuaRealm(auth)) {
          cam.evidence['isapi'] = '401 $auth'.trim();
          hints.write(' $auth');
          // Un endpoint ISAPI protégé (et pas un 404) est typique Hikvision / OEM.
          cam.protocols.add(ManagementProtocol.isapi);
          cameraLike = true;
        } else if (isapi.ok && isapi.body.contains('DeviceInfo')) {
          final info = DeviceInfo.parse(isapi.body);
          cam.model ??= info.model;
          cam.serialNumber ??= info.serialNumber;
          cam.mac ??= info.macAddress;
          cam.firmware ??= info.firmwareVersion;
          cam.name ??= info.deviceName;
          hints.write(' ${info.manufacturer ?? ''} ${info.model ?? ''}');
          cam.protocols.add(ManagementProtocol.isapi);
          cameraLike = true;
        }
        if (!cam.protocols.contains(ManagementProtocol.isapi)) {
          final cgi = await client.get('/cgi-bin/magicBox.cgi?action=getDeviceType');
          final cgiAuth = cgi.headers['www-authenticate']?.join(' ') ?? '';
          if (cgi.statusCode == 401 && _isDahuaRealm(cgiAuth)) {
            cam.evidence['dahua.cgi'] = '401 $cgiAuth';
            cam.protocols.add(ManagementProtocol.dahuaCgi);
            cameraLike = true;
          }
        }
        final root = await client.get('/');
        final body = root.body.length > 20000 ? root.body.substring(0, 20000) : root.body;
        if (RegExp(r'hikvision|doc/page/login\.asp|webComponents', caseSensitive: false).hasMatch(body)) {
          hints.write(' hikvision');
          cameraLike = true;
        }
        if (RegExp(r'honeywell', caseSensitive: false).hasMatch(body)) {
          hints.write(' honeywell');
          cameraLike = true;
        }
        if (RegExp(r'dahua|jsCore/rpcCore|<title>\s*WEB SERVICE\s*</title>', caseSensitive: false).hasMatch(body)) {
          hints.write(' dahua');
          cameraLike = true;
        }
        if (base.scheme == 'http') {
          cam.httpPort ??= base.port;
        } else {
          cam.httpsPort ??= base.port;
        }
      } on CameraException {
        // Port ouvert mais pas de HTTP exploitable.
      } finally {
        client.close();
      }
    }

    final onvif = await onvifFuture;
    if (onvif != null) {
      cam.mergeFrom(onvif);
      hints.write(' ${onvif.evidence['onvif.scopes'] ?? ''}');
      cameraLike = true;
    }

    // Le modèle exact, qui distingue Imou de Dahua, n'est lisible sans mot de passe que par DHDiscover.
    final dahuaLike = openPorts.contains(37777) ||
        cam.protocols.contains(ManagementProtocol.dahuaCgi) ||
        Vendor.fromText(hints.toString()).isDahuaFamily;
    if (dahuaLike) {
      final info = await DahuaDiscovery.probeHost(ip, timeout: onvifTimeout, port: dahuaPort);
      if (info != null) {
        // L'appareil peut annoncer une autre de ses adresses : on garde celle qui a répondu au scan.
        cam.mergeFrom(info);
        hints.write(' ${info.vendor.label} ${info.model ?? ''}');
      }
      cameraLike = true;
    }

    final vendor = Vendor.fromText(hints.toString());
    if (vendor != Vendor.unknown) {
      cam.vendor = vendor;
    } else if (cam.protocols.contains(ManagementProtocol.isapi)) {
      cam.vendor = Vendor.hikvision;
    } else if (dahuaLike) {
      cam.vendor = Vendor.dahua;
    } else if (onvif != null) {
      cam.vendor = Vendor.onvifGeneric;
    }
    if (cam.sdkPort != null && cam.vendor == Vendor.unknown) cameraLike = true;

    if (!cameraLike && !includeUnknown) return null;
    return cam;
  }

  /// Les appareils Dahua demandent `Digest realm="Login to <identifiant>"`.
  static bool _isDahuaRealm(String auth) => RegExp(r'realm="?Login to ', caseSensitive: false).hasMatch(auth);
}
