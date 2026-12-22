import 'hikvision_isapi.dart' show NtpConfig;
import 'http_auth.dart';
import 'models.dart';

/// Informations lues par `magicBox.cgi`.
class DahuaDeviceInfo {
  DahuaDeviceInfo({this.model, this.serialNumber, this.firmwareVersion, this.name, this.manufacturer, this.mac});
  final String? model;
  final String? serialNumber;
  final String? firmwareVersion;
  final String? name;
  final String? manufacturer;
  final String? mac;

  Vendor get vendor {
    final v = Vendor.fromText('$manufacturer $model');
    return v == Vendor.unknown ? Vendor.dahua : v;
  }
}

/// Client de l'API HTTP Dahua (`/cgi-bin/*.cgi`, authentification Digest).
///
/// Une partie des caméras Imou l'expose aussi ; pour les autres, passer par ONVIF.
class DahuaCgiClient {
  DahuaCgiClient(this.http);

  factory DahuaCgiClient.connect(Uri baseUri, {required String username, required String password}) =>
      DahuaCgiClient(CameraHttpClient(baseUri: baseUri, username: username, password: password));

  final CameraHttpClient http;

  void close() => http.close();

  Future<DahuaDeviceInfo> deviceInfo() async {
    // Premier appel obligatoire (vérifie les identifiants), les suivants varient selon les firmwares.
    final sys = parseKeyValues(await _get('magicBox.cgi', 'getSystemInfo'));
    final type = await _optional('getDeviceType');
    final version = await _optional('getSoftwareVersion');
    final name = await _optional('getMachineName');
    final vendor = await _optional('getVendor');
    String? mac;
    try {
      final net = await _config('Network');
      mac = net['Network.${_interface(net)}.PhysicalAddress'];
    } on CameraException {
      mac = null;
    }
    return DahuaDeviceInfo(
      model: type['type'] ?? sys['deviceType'],
      serialNumber: sys['serialNumber'],
      firmwareVersion: version['version'],
      name: name['name'],
      manufacturer: vendor['vendor'],
      mac: mac,
    );
  }

  Future<NetworkConfig> getNetwork() async {
    final c = await _config('Network');
    final prefix = 'Network.${_interface(c)}';
    String? v(String key) {
      final t = c['$prefix.$key'];
      return t == null || t.isEmpty ? null : t;
    }

    return NetworkConfig(
      ip: v('IPAddress') ?? '',
      subnetMask: v('SubnetMask') ?? '',
      gateway: v('DefaultGateway'),
      dhcp: v('DhcpEnable') == 'true',
      primaryDns: v('DnsServers[0]'),
      secondaryDns: v('DnsServers[1]'),
    );
  }

  /// Change l'adressage IPv4 ; pris en compte tout de suite, sans redémarrage.
  Future<void> setNetwork(NetworkConfig cfg) async {
    final prefix = 'Network.${_interface(await _config('Network'))}';
    try {
      await _setConfig({
        '$prefix.DhcpEnable': '${cfg.dhcp}',
        if (!cfg.dhcp) ...{
          '$prefix.IPAddress': cfg.ip,
          '$prefix.SubnetMask': cfg.subnetMask,
          '$prefix.DefaultGateway': ?cfg.gateway,
        },
        '$prefix.DnsServers[0]': ?cfg.primaryDns,
        '$prefix.DnsServers[1]': ?cfg.secondaryDns,
      });
    } on CameraException catch (e) {
      if (e.statusCode != null) rethrow;
      // La lecture vient de réussir : la connexion coupée vient sans doute du changement d'adresse.
      throw CameraException('La caméra n\'a pas confirmé, elle a peut-être déjà changé d\'adresse : '
          'relancez une recherche pour vérifier');
    }
  }

  Future<void> changePassword({
    required String newPassword,
    required String currentPassword,
    String userName = 'admin',
  }) =>
      _command('userManager.cgi', 'modifyPassword',
          {'name': userName, 'pwd': newPassword, 'pwdOld': currentPassword});

  Future<void> setDeviceName(String name) => _setConfig({'General.MachineName': name});

  Future<void> setNtp(NtpConfig ntp) => _setConfig({
        'NTP.Enable': 'true',
        'NTP.Address': ntp.server,
        'NTP.Port': '${ntp.port}',
        'NTP.UpdatePeriod': '${ntp.intervalMinutes}',
      });

  /// Image instantanée (JPEG), `null` si la caméra n'en fournit pas.
  Future<List<int>?> snapshot({int channel = 1}) async {
    final r = await http.get('/cgi-bin/snapshot.cgi?channel=$channel');
    return r.ok && r.headers.contentType?.primaryType == 'image' ? r.bytes : null;
  }

  Future<void> reboot() => _command('magicBox.cgi', 'reboot');

  /// Accès direct à un CGI de lecture (`clé=valeur`) ou de commande (`OK`).
  Future<Map<String, String>> query(String cgi, String action, [Map<String, String> params = const {}]) async =>
      parseKeyValues(await _get(cgi, action, params));
  Future<void> command(String cgi, String action, [Map<String, String> params = const {}]) =>
      _command(cgi, action, params);

  /// Lignes `clé=valeur` ; le préfixe `table.` de `getConfig` est retiré.
  static Map<String, String> parseKeyValues(String body) {
    final out = <String, String>{};
    for (final line in body.split(RegExp(r'\r?\n'))) {
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      out[line.substring(0, eq).trim().replaceFirst(RegExp(r'^table\.'), '')] = line.substring(eq + 1).trim();
    }
    return out;
  }

  /// Interface qui porte l'adresse contactée, sinon celle par défaut (`eth0`, `eth2` en Wi-Fi...).
  String _interface(Map<String, String> config) {
    for (final MapEntry(:key, :value) in config.entries) {
      final m = RegExp(r'^Network\.([^.]+)\.IPAddress$').firstMatch(key);
      if (m != null && value == http.baseUri.host) return m.group(1)!;
    }
    return config['Network.DefaultInterface'] ?? 'eth0';
  }

  Future<Map<String, String>> _config(String name) async =>
      parseKeyValues(await _get('configManager.cgi', 'getConfig', {'name': name}));

  Future<void> _setConfig(Map<String, String> values) => _command('configManager.cgi', 'setConfig', values);

  Future<Map<String, String>> _optional(String action) async {
    try {
      return parseKeyValues(await _get('magicBox.cgi', action));
    } on CameraException {
      return const {};
    }
  }

  Future<void> _command(String cgi, String action, [Map<String, String> params = const {}]) async {
    final body = await _get(cgi, action, params);
    if (!body.trim().toUpperCase().startsWith('OK')) {
      throw CameraException('Modification refusée par la caméra [$cgi $action]', statusCode: 200, body: body);
    }
  }

  Future<String> _get(String cgi, String action, [Map<String, String> params = const {}]) async {
    final query = [
      'action=$action',
      for (final MapEntry(:key, :value) in params.entries) '$key=${Uri.encodeComponent(value)}',
    ].join('&');
    final r = await http.get('/cgi-bin/$cgi?$query');
    if (!r.ok) {
      final msg = switch (r.statusCode) {
        401 => 'Identifiants refusés',
        403 => 'Action refusée par la caméra',
        404 || 501 => 'Fonction non supportée par ce firmware',
        _ => 'Erreur caméra',
      };
      // Jamais les paramètres : ils peuvent contenir un mot de passe.
      throw CameraException('$msg [$cgi $action]', statusCode: r.statusCode, body: r.body);
    }
    return r.body;
  }
}
