/// Marque détectée pour un appareil.
enum Vendor {
  hikvision('Hikvision'),
  honeywell('Honeywell'),
  dahua('Dahua'),
  imou('Imou'),
  onvifGeneric('ONVIF (autre)'),
  unknown('Inconnu');

  const Vendor(this.label);
  final String label;

  /// Marques proposées dans les filtres de recherche.
  static const brands = [hikvision, honeywell, dahua, imou];

  /// Imou est la marque grand public de Dahua : mêmes protocoles.
  bool get isDahuaFamily => this == dahua || this == imou;

  /// Déduit la marque d'un texte libre (fabricant, modèle, realm HTTP...).
  static Vendor fromText(String? text) {
    if (text == null || text.isEmpty) return Vendor.unknown;
    final t = text.toLowerCase();
    // Noms explicites d'abord : ils priment sur les modèles, dont les préfixes se recoupent.
    if (t.contains('honeywell')) return Vendor.honeywell;
    if (RegExp(r'\b(imou|lechange)').hasMatch(t)) return Vendor.imou;
    if (RegExp(r'hikvision|hikweb|app-webs|dnvrs-webs').hasMatch(t)) return Vendor.hikvision;
    // Imou : IPC-C22E, IPC-G26EP, IPC-TA32CP, DB61i... (une lettre et un ou deux chiffres ;
    // HiLook, marque Hikvision, en a trois : IPC-T221H). Avant « dahua », que certaines annoncent.
    if (RegExp(r'\bipc-(ta|gs|[acdfgkst])\d{1,2}(?!\d)|\bdb6\di\b').hasMatch(t)) return Vendor.imou;
    // Dahua : IPC-HFW2431S, DH-SD49225, NVR4104HS, VTO2111D... Avant Honeywell, car « HFW2 » ressemble à HFD6GR1.
    if (RegExp(r'dahua|\bdhi?-[a-z]|\bipc-[hepm][a-z]+\d|\bsd\d[a-z]?\d{2}|\b[nx]vr\d{4}|\bvt[oh]\d{4}').hasMatch(t)) {
      return Vendor.dahua;
    }
    // Modèles Honeywell 30/60 Series : HC30W45R2, HBD2PER1, H4W4PER3, HFD6GR1...
    if (RegExp(r'\bh(c\d{2}|[bcf][dw]\d|[234]w\d|dzp|ed\d)').hasMatch(t)) return Vendor.honeywell;
    if (RegExp(r'\b(ds|ids|ipc)-\d').hasMatch(t)) return Vendor.hikvision;
    return Vendor.unknown;
  }
}

/// Méthode par laquelle un appareil a été trouvé.
enum DiscoverySource {
  sadp('SADP'),
  wsDiscovery('ONVIF'),
  dahua('DHDiscover'),
  rangeScan('Scan IP');

  const DiscoverySource(this.label);
  final String label;
}

/// Protocoles de gestion utilisables sur l'appareil.
enum ManagementProtocol { isapi, dahuaCgi, onvif }

/// Paramètres réseau IPv4.
class NetworkConfig {
  const NetworkConfig({
    required this.ip,
    required this.subnetMask,
    this.gateway,
    this.dhcp = false,
    this.primaryDns,
    this.secondaryDns,
  });

  final String ip;
  final String subnetMask;
  final String? gateway;
  final bool dhcp;
  final String? primaryDns;
  final String? secondaryDns;

  /// Longueur de préfixe CIDR correspondant au masque (ex. 255.255.255.0 → 24).
  int get prefixLength => maskToPrefix(subnetMask);

  NetworkConfig copyWith({
    String? ip,
    String? subnetMask,
    String? gateway,
    bool? dhcp,
    String? primaryDns,
    String? secondaryDns,
  }) =>
      NetworkConfig(
        ip: ip ?? this.ip,
        subnetMask: subnetMask ?? this.subnetMask,
        gateway: gateway ?? this.gateway,
        dhcp: dhcp ?? this.dhcp,
        primaryDns: primaryDns ?? this.primaryDns,
        secondaryDns: secondaryDns ?? this.secondaryDns,
      );

  @override
  String toString() =>
      'NetworkConfig($ip/$subnetMask gw=$gateway dhcp=$dhcp dns=$primaryDns,$secondaryDns)';

  static int maskToPrefix(String mask) {
    var bits = 0;
    for (final part in mask.split('.')) {
      var v = int.parse(part);
      while (v > 0) {
        bits += v & 1;
        v >>= 1;
      }
    }
    return bits;
  }

  static String prefixToMask(int prefix) {
    final v = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    return [24, 16, 8, 0].map((s) => (v >> s) & 0xFF).join('.');
  }
}

/// Un appareil trouvé sur le réseau, fusionné à partir d'une ou plusieurs sources.
class DiscoveredCamera {
  DiscoveredCamera({
    required this.ip,
    this.vendor = Vendor.unknown,
    this.model,
    this.serialNumber,
    this.mac,
    this.firmware,
    this.subnetMask,
    this.gateway,
    this.dhcp,
    this.activated,
    this.httpPort,
    this.httpsPort,
    this.sdkPort,
    this.rtspPort,
    this.onvifXAddrs = const [],
    this.name,
    Set<DiscoverySource>? sources,
    Set<ManagementProtocol>? protocols,
    Map<String, String>? evidence,
  })  : sources = sources ?? {},
        protocols = protocols ?? {},
        evidence = evidence ?? {};

  String ip;
  Vendor vendor;
  String? model;
  String? serialNumber;
  String? mac;
  String? firmware;
  String? subnetMask;
  String? gateway;
  bool? dhcp;

  /// `false` pour une caméra neuve, pas encore activée (Hikvision) ou initialisée (Dahua) (sans mot de passe).
  bool? activated;
  int? httpPort;
  int? httpsPort;
  int? sdkPort;
  int? rtspPort;
  List<String> onvifXAddrs;
  String? name;
  final Set<DiscoverySource> sources;
  final Set<ManagementProtocol> protocols;

  /// Indices bruts ayant servi à l'identification (en-tête Server, realm...).
  final Map<String, String> evidence;

  /// Nom donné à la caméra ; `null` s'il est absent ou n'apprend rien
  /// (nom d'usine, ou marque et modèle répétés comme dans beaucoup d'annonces ONVIF).
  String? get displayName {
    final n = name?.trim() ?? '';
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
    var rest = plain(n);
    for (final known in [model, vendor.label]) {
      if (known != null) rest = rest.replaceAll(plain(known), '');
    }
    const factory = {'', 'ipcamera', 'ipdome', 'ipcam', 'networkcamera', 'onvif', 'camera', 'ipc'};
    return factory.contains(rest) ? null : n;
  }

  /// Clé de fusion : MAC si connue, sinon IP.
  String get key => normalizedMac ?? ip;

  String? get normalizedMac => mac == null || mac!.isEmpty
      ? null
      : mac!.toLowerCase().replaceAll(RegExp(r'[^0-9a-f]'), '');

  /// Fusionne les informations de [other] (même appareil vu par une autre source).
  void mergeFrom(DiscoveredCamera other) {
    if (vendor == Vendor.unknown || vendor == Vendor.onvifGeneric) {
      if (other.vendor != Vendor.unknown) vendor = other.vendor;
    } else if (vendor == Vendor.dahua && (other.vendor == Vendor.imou || other.vendor == Vendor.honeywell)) {
      vendor = other.vendor; // « Dahua » est l'hypothèse par défaut du protocole, l'autre source est plus précise.
    }
    model ??= other.model;
    serialNumber ??= other.serialNumber;
    mac ??= other.mac;
    firmware ??= other.firmware;
    subnetMask ??= other.subnetMask;
    gateway ??= other.gateway;
    dhcp ??= other.dhcp;
    activated ??= other.activated;
    httpPort ??= other.httpPort;
    httpsPort ??= other.httpsPort;
    sdkPort ??= other.sdkPort;
    rtspPort ??= other.rtspPort;
    if (displayName == null) name = other.name ?? name;
    if (onvifXAddrs.isEmpty) onvifXAddrs = other.onvifXAddrs;
    sources.addAll(other.sources);
    protocols.addAll(other.protocols);
    other.evidence.forEach((k, v) => evidence.putIfAbsent(k, () => v));
  }

  /// Reporte la configuration réseau lue ou écrite sur l'appareil (sauf l'IP,
  /// qui reste celle par laquelle on le joint).
  void applyNetwork(NetworkConfig? net) {
    if (net == null) return;
    subnetMask = net.subnetMask;
    gateway = net.gateway;
    dhcp = net.dhcp;
  }

  /// URL de base HTTP(S) pour ISAPI et les CGI Dahua.
  Uri get baseUri => httpPort == null && httpsPort != null
      ? Uri(scheme: 'https', host: ip, port: httpsPort)
      : Uri(scheme: 'http', host: ip, port: httpPort ?? 80);

  @override
  String toString() =>
      'DiscoveredCamera($ip ${vendor.label} $model sn=$serialNumber mac=$mac via ${sources.map((s) => s.label).join('+')})';
}
