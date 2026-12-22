import 'package:xml/xml.dart';

import 'http_auth.dart';
import 'models.dart';
import 'xml_util.dart';

/// Informations `/ISAPI/System/deviceInfo`.
class DeviceInfo {
  DeviceInfo({
    this.deviceName,
    this.deviceId,
    this.model,
    this.serialNumber,
    this.macAddress,
    this.firmwareVersion,
    this.firmwareReleasedDate,
    this.deviceType,
    this.manufacturer,
  });

  final String? deviceName;
  final String? deviceId;
  final String? model;
  final String? serialNumber;
  final String? macAddress;
  final String? firmwareVersion;
  final String? firmwareReleasedDate;
  final String? deviceType;
  final String? manufacturer;

  Vendor get vendor {
    final v = Vendor.fromText('$manufacturer $model');
    return v == Vendor.unknown ? Vendor.hikvision : v;
  }

  static DeviceInfo parse(String xml) {
    final doc = XmlDocument.parse(xml);
    String? t(String n) => textAt(doc, 'DeviceInfo/$n');
    return DeviceInfo(
      deviceName: t('deviceName'),
      deviceId: t('deviceID'),
      model: t('model'),
      serialNumber: t('serialNumber'),
      macAddress: t('macAddress'),
      firmwareVersion: t('firmwareVersion'),
      firmwareReleasedDate: t('firmwareReleasedDate'),
      deviceType: t('deviceType'),
      manufacturer: t('manufacturer') ?? t('customizedInfo'),
    );
  }
}

/// Paramètres NTP.
class NtpConfig {
  const NtpConfig({required this.server, this.port = 123, this.intervalMinutes = 60});
  final String server;
  final int port;
  final int intervalMinutes;
}

/// Client ISAPI Hikvision (et Honeywell OEM Hikvision).
///
/// Chaque modification lit d'abord la configuration courante, change
/// uniquement les champs voulus et renvoie le document complet : on reste
/// ainsi compatible avec les variantes de schéma des différents firmwares.
class HikvisionIsapiClient {
  HikvisionIsapiClient(this.http);

  factory HikvisionIsapiClient.connect(Uri baseUri, {required String username, required String password}) =>
      HikvisionIsapiClient(CameraHttpClient(baseUri: baseUri, username: username, password: password));

  final CameraHttpClient http;

  void close() => http.close();

  Future<DeviceInfo> deviceInfo() async => DeviceInfo.parse(await _get('/ISAPI/System/deviceInfo'));

  Future<NetworkConfig> getNetwork({int interfaceId = 1}) async {
    final doc = XmlDocument.parse(await _get(_ipPath(interfaceId)));
    String? t(String p) => textAt(doc, 'IPAddress/$p');
    return NetworkConfig(
      ip: t('ipAddress') ?? '',
      subnetMask: t('subnetMask') ?? '',
      gateway: t('DefaultGateway/ipAddress'),
      dhcp: t('addressingType') == 'dynamic',
      primaryDns: t('PrimaryDNS/ipAddress'),
      secondaryDns: t('SecondaryDNS/ipAddress'),
    );
  }

  /// Change l'adressage IPv4. La caméra devient joignable à la nouvelle IP
  /// (redémarrage parfois requis : voir [IsapiStatus.rebootRequired]).
  Future<IsapiStatus> setNetwork(NetworkConfig cfg, {int interfaceId = 1}) async {
    final doc = XmlDocument.parse(await _get(_ipPath(interfaceId)));
    final root = findElement(doc, 'IPAddress')!;
    setChildText(root, 'addressingType', cfg.dhcp ? 'dynamic' : 'static');
    if (!cfg.dhcp) {
      setChildText(root, 'ipAddress', cfg.ip);
      setChildText(root, 'subnetMask', cfg.subnetMask);
      if (cfg.gateway != null) setChildText(ensureChild(root, 'DefaultGateway'), 'ipAddress', cfg.gateway!);
    }
    if (cfg.primaryDns != null) setChildText(ensureChild(root, 'PrimaryDNS'), 'ipAddress', cfg.primaryDns!);
    if (cfg.secondaryDns != null) {
      setChildText(ensureChild(root, 'SecondaryDNS'), 'ipAddress', cfg.secondaryDns!);
    }
    return _put(_ipPath(interfaceId), doc.toXmlString());
  }

  /// Change le mot de passe de [userName] (par défaut `admin`).
  ///
  /// [currentPassword] est exigé par les firmwares récents (`loginPassword`).
  Future<IsapiStatus> changePassword({
    required String newPassword,
    required String currentPassword,
    String userName = 'admin',
  }) async {
    final users = XmlDocument.parse(await _get('/ISAPI/Security/users'));
    final user = users.descendantElements
        .where((e) => e.localName == 'User')
        .where((e) => textAt(e, 'userName') == userName)
        .firstOrNull;
    if (user == null) throw CameraException('Utilisateur « $userName » introuvable');
    final id = textAt(user, 'id') ?? '1';
    final body = '<?xml version="1.0" encoding="UTF-8"?>'
        '<User version="2.0" xmlns="http://www.hikvision.com/ver20/XMLSchema">'
        '<id>${xmlEscape(id)}</id><userName>${xmlEscape(userName)}</userName>'
        '<password>${xmlEscape(newPassword)}</password>'
        '<loginPassword>${xmlEscape(currentPassword)}</loginPassword>'
        '</User>';
    return _put('/ISAPI/Security/users/$id', body);
  }

  Future<IsapiStatus> setDeviceName(String name) async {
    final doc = XmlDocument.parse(await _get('/ISAPI/System/deviceInfo'));
    setChildText(findElement(doc, 'DeviceInfo')!, 'deviceName', name);
    return _put('/ISAPI/System/deviceInfo', doc.toXmlString());
  }

  /// Passe l'horloge en mode NTP et configure le serveur.
  Future<IsapiStatus> setNtp(NtpConfig ntp) async {
    final time = XmlDocument.parse(await _get('/ISAPI/System/time'));
    setChildText(findElement(time, 'Time')!, 'timeMode', 'NTP');
    final s1 = await _put('/ISAPI/System/time', time.toXmlString());

    final doc = XmlDocument.parse(await _get('/ISAPI/System/time/ntpServers/1'));
    final root = findElement(doc, 'NTPServer')!;
    final isIp = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(ntp.server);
    setChildText(root, 'addressingFormatType', isIp ? 'ipaddress' : 'hostname');
    setChildText(root, isIp ? 'ipAddress' : 'hostName', ntp.server);
    setChildText(root, 'portNo', '${ntp.port}');
    setChildText(root, 'synchronizeInterval', '${ntp.intervalMinutes}');
    final s2 = await _put('/ISAPI/System/time/ntpServers/1', doc.toXmlString());
    return s2.rebootRequired ? s2 : s1.rebootRequired ? s1 : s2;
  }

  /// Image instantanée du flux principal (JPEG), `null` si la caméra n'en fournit pas.
  Future<List<int>?> snapshot({int channel = 101}) async {
    final r = await http.get('/ISAPI/Streaming/channels/$channel/picture');
    if (!r.ok) return null;
    final type = r.headers.contentType?.primaryType;
    return type == null || type == 'image' ? r.bytes : null;
  }

  Future<IsapiStatus> reboot() => _put('/ISAPI/System/reboot', '');

  /// Accès direct à une ressource ISAPI (PTZ...).
  Future<String> getXml(String path) => _get(path);
  Future<IsapiStatus> putXml(String path, String body) => _put(path, body);

  static String _ipPath(int id) => '/ISAPI/System/Network/interfaces/$id/ipAddress';

  Future<String> _get(String path) async {
    final r = await http.get(path);
    if (!r.ok) throw _error(r, 'GET $path');
    return r.body;
  }

  Future<IsapiStatus> _put(String path, String body) async {
    final r = await http.put(path, body);
    final status = IsapiStatus.tryParse(r.body);
    if (!r.ok) throw _error(r, 'PUT $path', status);
    return status ?? IsapiStatus(1, 'OK', 'ok');
  }

  CameraException _error(CameraResponse r, String what, [IsapiStatus? status]) {
    status ??= IsapiStatus.tryParse(r.body);
    final msg = switch (r.statusCode) {
      401 => 'Identifiants refusés',
      403 => 'Action refusée par la caméra',
      404 => 'Fonction non supportée par ce firmware',
      _ => 'Erreur caméra',
    };
    final detail = status == null ? '' : ' : ${status.statusString} (${status.subStatusCode})';
    return CameraException('$msg [$what]$detail', statusCode: r.statusCode, body: r.body);
  }
}

/// Réponse `<ResponseStatus>` ISAPI.
class IsapiStatus {
  IsapiStatus(this.statusCode, this.statusString, this.subStatusCode);
  final int statusCode;
  final String statusString;
  final String subStatusCode;

  /// Code 7 : la modification ne prend effet qu'après redémarrage.
  bool get rebootRequired => statusCode == 7;
  bool get ok => statusCode == 1 || statusCode == 7;

  static IsapiStatus? tryParse(String body) {
    if (!body.contains('ResponseStatus')) return null;
    try {
      final doc = XmlDocument.parse(body);
      return IsapiStatus(
        int.tryParse(textAt(doc, 'ResponseStatus/statusCode') ?? '') ?? 0,
        textAt(doc, 'ResponseStatus/statusString') ?? '',
        textAt(doc, 'ResponseStatus/subStatusCode') ?? '',
      );
    } on XmlException {
      return null;
    }
  }
}
