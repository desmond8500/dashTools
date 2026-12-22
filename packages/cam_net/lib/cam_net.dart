/// Découverte et reconfiguration de caméras IP Hikvision, Honeywell, Dahua et Imou.
///
/// Quatre sources de découverte complémentaires :
/// * [SadpDiscovery] : protocole SADP Hikvision (UDP 37020, multicast, réseau local) ;
/// * [WsDiscovery] : ONVIF WS-Discovery (UDP 3702, multicast ou unicast) ;
/// * [DahuaDiscovery] : protocole DHDiscover Dahua / Imou (UDP 37810, réseau local) ;
/// * [RangeScanner] : scan d'une plage IP quelconque (TCP + empreinte HTTP),
///   seul moyen d'atteindre un sous-réseau routé.
///
/// Reconfiguration via [HikvisionIsapiClient], [DahuaCgiClient] et [OnvifClient].
library;

export 'src/models.dart';
export 'src/ip_range.dart';
export 'src/sadp.dart';
export 'src/ws_discovery.dart';
export 'src/dahua_discovery.dart';
export 'src/fingerprint.dart';
export 'src/range_scanner.dart';
export 'src/http_auth.dart';
export 'src/hikvision_isapi.dart';
export 'src/dahua_cgi.dart';
export 'src/imou_cloud.dart';
export 'src/onvif.dart';
export 'src/ptz.dart';
export 'src/discovery_service.dart';
