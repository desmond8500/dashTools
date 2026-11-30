import 'ipv4.dart';

/// Configuration IPv4 à appliquer sur une carte réseau.
class IpSettings {
  const IpSettings({required this.dhcp, this.ip, this.mask, this.gateway, this.dnsAuto = true, this.dns = const []});

  const IpSettings.dhcp() : this(dhcp: true);

  /// Adresse obtenue par DHCP. Sinon [ip] / [mask] sont obligatoires.
  final bool dhcp;
  final String? ip;

  /// Masque en notation pointée (`255.255.255.0`).
  final String? mask;
  final String? gateway;

  /// DNS fournis par le DHCP. Toujours faux en adressage statique.
  final bool dnsAuto;

  /// Serveurs DNS manuels, dans l'ordre (vide = aucun).
  final List<String> dns;

  bool get effectiveDnsAuto => dhcp && dnsAuto;

  int? get prefix => mask == null ? null : Ipv4.maskToPrefix(mask!);

  /// Problèmes bloquants, en français. Vide si la configuration est valide.
  List<String> validate() {
    final out = <String>[];
    if (!dhcp) {
      final ipV = ip == null ? null : Ipv4.tryParse(ip!);
      if (ipV == null) {
        out.add('Adresse IP invalide');
      } else if (ipV == 0 || ipV >> 24 == 127 || ipV >> 28 >= 14) {
        out.add('Adresse IP non utilisable (${ip!})');
      }
      final p = prefix;
      if (p == null || p < 1 || p > 32) {
        out.add('Masque invalide');
      } else if (ipV != null && p < 31) {
        final host = ipV & ~Ipv4.maskOf(p) & 0xFFFFFFFF;
        if (host == 0) out.add('${ip!} est l\'adresse du réseau, pas d\'un hôte');
        if (host == ~Ipv4.maskOf(p) & 0xFFFFFFFF) out.add('${ip!} est l\'adresse de broadcast');
      }
      final gw = gateway;
      if (gw != null && gw.isNotEmpty) {
        if (!Ipv4.isValid(gw)) {
          out.add('Passerelle invalide');
        } else if (ipV != null && p != null && p <= 32) {
          if (!Ipv4.sameSubnet(ip!, gw, p)) out.add('La passerelle $gw n\'est pas dans le sous-réseau de ${ip!}/$p');
          if (gw == ip) out.add('La passerelle ne peut pas être l\'adresse de la carte');
        }
      }
    }
    if (!effectiveDnsAuto) {
      for (final d in dns) {
        if (!Ipv4.isValid(d)) out.add('Serveur DNS invalide : $d');
      }
    }
    return out;
  }

  /// Résumé court, ex. `Statique 192.168.1.10/24 · GW 192.168.1.1 · DNS 8.8.8.8`.
  String get summary {
    final parts = <String>[
      dhcp ? 'DHCP' : 'Statique ${ip ?? '?'}${prefix != null ? '/$prefix' : ''}',
      if (!dhcp && gateway != null && gateway!.isNotEmpty) 'GW $gateway',
      if (effectiveDnsAuto) 'DNS auto' else if (dns.isNotEmpty) 'DNS ${dns.join(', ')}' else 'Sans DNS',
    ];
    return parts.join(' · ');
  }

  IpSettings normalized() => IpSettings(
    dhcp: dhcp,
    ip: dhcp ? null : ip?.trim(),
    mask: dhcp ? null : (prefix != null ? Ipv4.prefixToMask(prefix!) : mask?.trim()),
    gateway: dhcp || gateway == null || gateway!.trim().isEmpty ? null : gateway!.trim(),
    dnsAuto: dhcp && dnsAuto,
    dns: dhcp && dnsAuto
        ? const []
        : [
            for (final d in dns)
              if (d.trim().isNotEmpty) d.trim(),
          ],
  );

  Map<String, Object?> toJson() => {
    'dhcp': dhcp,
    if (ip != null) 'ip': ip,
    if (mask != null) 'mask': mask,
    if (gateway != null) 'gateway': gateway,
    'dnsAuto': dnsAuto,
    'dns': dns,
  };

  factory IpSettings.fromJson(Map<String, Object?> j) => IpSettings(
    dhcp: j['dhcp'] == true,
    ip: j['ip'] as String?,
    mask: j['mask'] as String?,
    gateway: j['gateway'] as String?,
    dnsAuto: j['dnsAuto'] != false,
    dns: [for (final d in (j['dns'] as List?) ?? const []) d.toString()],
  );

  @override
  bool operator ==(Object other) =>
      other is IpSettings &&
      other.dhcp == dhcp &&
      other.ip == ip &&
      other.mask == mask &&
      other.gateway == gateway &&
      other.dnsAuto == dnsAuto &&
      other.dns.join(',') == dns.join(',');

  @override
  int get hashCode => Object.hash(dhcp, ip, mask, gateway, dnsAuto, dns.join(','));

  @override
  String toString() => 'IpSettings($summary)';
}

enum AdapterKind {
  ethernet('Ethernet'),
  wifi('Wi-Fi'),
  other('Autre');

  const AdapterKind(this.label);
  final String label;
}

/// Adresse IPv4 configurée sur une carte.
class IpAddress {
  const IpAddress(this.ip, this.prefix);
  final String ip;
  final int prefix;

  String get mask => Ipv4.prefixToMask(prefix);

  @override
  String toString() => '$ip/$prefix';
}

/// Carte réseau du PC et sa configuration IPv4 actuelle.
class NetAdapter {
  const NetAdapter({
    required this.id,
    required this.name,
    this.description,
    this.mac,
    this.kind = AdapterKind.other,
    this.connected = false,
    this.dhcp = false,
    this.dnsAuto = true,
    this.addresses = const [],
    this.gateway,
    this.dns = const [],
    this.configurable = true,
    this.note,
  });

  /// Identifiant propre au système (index Windows, profil NetworkManager, service macOS).
  final String id;
  final String name;
  final String? description;
  final String? mac;
  final AdapterKind kind;
  final bool connected;
  final bool dhcp;
  final bool dnsAuto;
  final List<IpAddress> addresses;
  final String? gateway;
  final List<String> dns;

  /// Faux si la carte ne peut pas être modifiée ici (ex. pas de profil NetworkManager).
  final bool configurable;
  final String? note;

  IpAddress? get primary => addresses.isEmpty ? null : addresses.first;

  /// Configuration actuelle, prête à être modifiée ou enregistrée en profil.
  IpSettings get settings => IpSettings(
    dhcp: dhcp,
    ip: primary?.ip,
    mask: primary?.mask,
    gateway: gateway,
    dnsAuto: dhcp && dnsAuto,
    dns: dhcp && dnsAuto ? const [] : dns,
  );

  @override
  String toString() => 'NetAdapter($name, ${settings.summary})';
}

/// Profil de configuration réutilisable (« Bureau », « Labo caméras »...).
class NetProfile {
  const NetProfile({required this.id, required this.name, required this.settings, this.adapterName});

  final String id;
  final String name;
  final IpSettings settings;

  /// Carte préférée (nom), proposée en premier à l'application.
  final String? adapterName;

  NetProfile copyWith({String? name, IpSettings? settings, String? adapterName, bool clearAdapter = false}) =>
      NetProfile(
        id: id,
        name: name ?? this.name,
        settings: settings ?? this.settings,
        adapterName: clearAdapter ? null : adapterName ?? this.adapterName,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (adapterName != null) 'adapter': adapterName,
    'settings': settings.toJson(),
  };

  factory NetProfile.fromJson(Map<String, Object?> j) => NetProfile(
    id: j['id'] as String,
    name: j['name'] as String,
    adapterName: j['adapter'] as String?,
    settings: IpSettings.fromJson((j['settings'] as Map).cast<String, Object?>()),
  );
}

class NetConfigException implements Exception {
  const NetConfigException(this.message, {this.details, this.cancelled = false});
  final String message;

  /// Sortie brute des commandes, pour le diagnostic.
  final String? details;

  /// L'utilisateur a refusé l'élévation (UAC, polkit, mot de passe macOS).
  final bool cancelled;

  @override
  String toString() => details == null ? message : '$message\n$details';
}
