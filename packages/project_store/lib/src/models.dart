import 'dart:math';

/// Identifiant aléatoire (128 bits, hexadécimal).
String newId() {
  final r = Random.secure();
  return [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}

/// Catégorie d'un appareil enregistré.
enum DeviceKind {
  camera('Caméra'),
  recorder('Enregistreur (NVR / DVR)'),
  accessControl('Contrôle d\'accès / interphone'),
  alarm('Alarme'),
  networkSwitch('Switch'),
  router('Routeur / box'),
  accessPoint('Point d\'accès Wi-Fi'),
  computer('PC / serveur'),
  other('Autre');

  const DeviceKind(this.label);
  final String label;

  static DeviceKind parse(Object? name) => values.firstWhere((k) => k.name == name, orElse: () => other);
}

/// Projet, ou sous-projet quand [parentId] est renseigné.
class Project {
  const Project({required this.id, required this.name, this.parentId, this.notes = ''});

  final String id;
  final String name;
  final String? parentId;

  /// Client, adresse du site, contact...
  final String notes;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (parentId != null) 'parentId': parentId,
    if (notes.isNotEmpty) 'notes': notes,
  };

  factory Project.fromJson(Map<String, Object?> j) => Project(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    parentId: j['parentId'] as String?,
    notes: j['notes'] as String? ?? '',
  );
}

/// Mot de passe chiffré (AES-256-GCM), illisible sans le mot de passe maître.
class Secret {
  const Secret({required this.nonce, required this.data});

  /// Base64.
  final String nonce;

  /// Texte chiffré suivi du code d'authentification, en base64.
  final String data;

  Map<String, Object?> toJson() => {'nonce': nonce, 'data': data};

  static Secret? fromJson(Object? j) =>
      j is Map ? Secret(nonce: j['nonce'] as String, data: j['data'] as String) : null;
}

/// Compte d'un service cloud (application Imou Open Platform).
class CloudAccount {
  const CloudAccount({required this.appId, required this.region, required this.secret});

  /// Contexte de chiffrement de [secret].
  static const context = 'imou-cloud';

  final String appId;
  final String region;
  final Secret secret;

  Map<String, Object?> toJson() => {'appId': appId, 'region': region, 'secret': secret.toJson()};

  static CloudAccount? fromJson(Object? j) {
    final secret = j is Map ? Secret.fromJson(j['secret']) : null;
    if (j is! Map || secret == null) return null;
    return CloudAccount(appId: j['appId'] as String, region: j['region'] as String? ?? '', secret: secret);
  }
}

/// Appareil enregistré dans un projet.
class SavedDevice {
  const SavedDevice({
    required this.id,
    required this.projectId,
    required this.name,
    this.kind = DeviceKind.other,
    this.brand = '',
    this.model = '',
    this.serialNumber = '',
    this.mac = '',
    this.firmware = '',
    this.location = '',
    this.ip = '',
    this.subnetMask = '',
    this.gateway = '',
    this.dhcp = false,
    this.httpPort,
    this.httpsPort,
    this.sdkPort,
    this.rtspPort,
    this.protocol,
    this.onvifUrl = '',
    this.username = '',
    this.password,
    this.notes = '',
    this.extras = const {},
  });

  final String id;
  final String projectId;
  final String name;
  final DeviceKind kind;
  final String brand;
  final String model;
  final String serialNumber;
  final String mac;
  final String firmware;

  /// Emplacement sur le site (« Hall, plafond »).
  final String location;
  final String ip;
  final String subnetMask;
  final String gateway;
  final bool dhcp;
  final int? httpPort;
  final int? httpsPort;
  final int? sdkPort;
  final int? rtspPort;

  /// Protocole de gestion (nom de `ManagementProtocol` pour une caméra).
  final String? protocol;

  /// Adresse du service ONVIF annoncée par la caméra.
  final String onvifUrl;
  final String username;
  final Secret? password;
  final String notes;

  /// Caractéristiques libres (« VLAN » : « 20 »...).
  final Map<String, String> extras;

  /// Même appareil physique : MAC, sinon numéro de série, sinon IP.
  bool sameDeviceAs({String mac = '', String serialNumber = '', String ip = ''}) {
    final a = _hex(this.mac), b = _hex(mac);
    if (a.isNotEmpty && b.isNotEmpty) return a == b;
    if (this.serialNumber.isNotEmpty && serialNumber.isNotEmpty) return this.serialNumber == serialNumber;
    return this.ip.isNotEmpty && this.ip == ip;
  }

  static String _hex(String s) => s.toLowerCase().replaceAll(RegExp('[^0-9a-f]'), '');

  /// Texte parcouru par la recherche (jamais le mot de passe).
  bool matches(String query) {
    final text = [
      name, kind.label, brand, model, serialNumber, mac, ip, location, notes, //
      ...extras.keys, ...extras.values,
    ].join('\n').toLowerCase();
    return query.toLowerCase().split(RegExp(r'\s+')).every(text.contains);
  }

  SavedDevice withProject(String projectId) => SavedDevice.fromJson({...toJson(), 'projectId': projectId});

  SavedDevice withPassword(Secret? password, {String? username}) =>
      SavedDevice.fromJson({...toJson(), 'password': password?.toJson(), 'username': username ?? this.username});

  Map<String, Object?> toJson() => {
    'id': id,
    'projectId': projectId,
    'name': name,
    'kind': kind.name,
    for (final (k, v) in [
      ('brand', brand),
      ('model', model),
      ('serialNumber', serialNumber),
      ('mac', mac),
      ('firmware', firmware),
      ('location', location),
      ('ip', ip),
      ('subnetMask', subnetMask),
      ('gateway', gateway),
      ('username', username),
      ('onvifUrl', onvifUrl),
      ('notes', notes),
    ])
      if (v.isNotEmpty) k: v,
    if (dhcp) 'dhcp': true,
    'httpPort': ?httpPort,
    'httpsPort': ?httpsPort,
    'sdkPort': ?sdkPort,
    'rtspPort': ?rtspPort,
    'protocol': ?protocol,
    'password': ?password?.toJson(),
    if (extras.isNotEmpty) 'extras': extras,
  };

  factory SavedDevice.fromJson(Map<String, Object?> j) {
    String s(String k) => j[k] as String? ?? '';
    return SavedDevice(
      id: j['id'] as String,
      projectId: j['projectId'] as String,
      name: s('name'),
      kind: DeviceKind.parse(j['kind']),
      brand: s('brand'),
      model: s('model'),
      serialNumber: s('serialNumber'),
      mac: s('mac'),
      firmware: s('firmware'),
      location: s('location'),
      ip: s('ip'),
      subnetMask: s('subnetMask'),
      gateway: s('gateway'),
      dhcp: j['dhcp'] == true,
      httpPort: j['httpPort'] as int?,
      httpsPort: j['httpsPort'] as int?,
      sdkPort: j['sdkPort'] as int?,
      rtspPort: j['rtspPort'] as int?,
      protocol: j['protocol'] as String?,
      onvifUrl: s('onvifUrl'),
      username: s('username'),
      password: Secret.fromJson(j['password']),
      notes: s('notes'),
      extras: {for (final e in ((j['extras'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
    );
  }
}
