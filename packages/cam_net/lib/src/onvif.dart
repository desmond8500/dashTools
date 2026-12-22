import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

import 'http_auth.dart';
import 'models.dart';
import 'xml_util.dart';

/// Informations `GetDeviceInformation`.
class OnvifDeviceInfo {
  OnvifDeviceInfo({this.manufacturer, this.model, this.firmwareVersion, this.serialNumber, this.hardwareId});
  final String? manufacturer;
  final String? model;
  final String? firmwareVersion;
  final String? serialNumber;
  final String? hardwareId;

  Vendor get vendor {
    final v = Vendor.fromText('$manufacturer $model');
    return v == Vendor.unknown ? Vendor.onvifGeneric : v;
  }
}

/// Interface réseau ONVIF (seuls les champs utiles à la reconfiguration).
class OnvifNetworkInterface {
  OnvifNetworkInterface({required this.token, this.ip, this.prefixLength, this.dhcp = false, this.mac});
  final String token;
  final String? ip;
  final int? prefixLength;
  final bool dhcp;
  final String? mac;
}

/// Erreur SOAP renvoyée par l'appareil.
class OnvifFault extends CameraException {
  OnvifFault(super.message, {super.statusCode, super.body});
}

/// Client ONVIF Device Management (profil S), utilisé pour Honeywell et
/// toute caméra ONVIF. Authentification WS-Security UsernameToken (digest),
/// avec repli sur l'authentification HTTP Digest.
class OnvifClient {
  OnvifClient({
    required this.deviceServiceUri,
    required this.username,
    required this.password,
    CameraHttpClient? http,
  }) : http = http ?? CameraHttpClient(baseUri: deviceServiceUri, username: username, password: password);

  /// URL du service device, ex. `http://192.168.1.64/onvif/device_service`.
  final Uri deviceServiceUri;
  final String username;
  final String password;
  final CameraHttpClient http;

  /// Décalage horloge caméra − horloge locale, pour l'horodatage WS-Security.
  Duration _clockOffset = Duration.zero;
  bool _synced = false;

  static Uri defaultServiceUri(String ip, {int port = 80, String scheme = 'http'}) =>
      Uri(scheme: scheme, host: ip, port: port, path: '/onvif/device_service');

  void close() => http.close();

  Future<OnvifDeviceInfo> deviceInfo() async {
    final r = await call('<tds:GetDeviceInformation/>');
    String? t(String n) => textAt(r, n);
    return OnvifDeviceInfo(
      manufacturer: t('Manufacturer'),
      model: t('Model'),
      firmwareVersion: t('FirmwareVersion'),
      serialNumber: t('SerialNumber'),
      hardwareId: t('HardwareId'),
    );
  }

  Future<List<OnvifNetworkInterface>> networkInterfaces() async {
    final r = await call('<tds:GetNetworkInterfaces/>');
    return r.descendantElements.where((e) => e.localName == 'NetworkInterfaces').map((ni) {
      final ipv4 = findElement(ni, 'IPv4');
      final cfg = ipv4 == null ? null : findElement(ipv4, 'Config');
      final manual = cfg == null ? null : findElement(cfg, 'Manual');
      final fromDhcp = cfg == null ? null : findElement(cfg, 'FromDHCP');
      final dhcp = (cfg == null ? null : textAt(cfg, 'DHCP')) == 'true';
      final addrSrc = dhcp && fromDhcp != null ? fromDhcp : manual;
      return OnvifNetworkInterface(
        token: ni.getAttribute('token') ?? '',
        ip: addrSrc == null ? null : textAt(addrSrc, 'Address'),
        prefixLength: addrSrc == null ? null : int.tryParse(textAt(addrSrc, 'PrefixLength') ?? ''),
        dhcp: dhcp,
        mac: textAt(ni, 'Info/HwAddress') ?? (findElement(ni, 'HwAddress')?.innerText),
      );
    }).toList();
  }

  Future<String?> defaultGateway() async {
    final r = await call('<tds:GetNetworkDefaultGateway/>');
    return textAt(r, 'IPv4Address');
  }

  /// Applique IP / masque / passerelle / DNS. Retourne `true` si un redémarrage est requis.
  Future<bool> setNetwork(NetworkConfig cfg) async {
    final ifaces = await networkInterfaces();
    if (ifaces.isEmpty) throw OnvifFault('Aucune interface réseau ONVIF');
    final token = xmlEscape(ifaces.first.token);
    final ipv4 = cfg.dhcp
        ? '<tt:IPv4><tt:Enabled>true</tt:Enabled><tt:DHCP>true</tt:DHCP></tt:IPv4>'
        : '<tt:IPv4><tt:Enabled>true</tt:Enabled><tt:Manual><tt:Address>${xmlEscape(cfg.ip)}</tt:Address>'
            '<tt:PrefixLength>${cfg.prefixLength}</tt:PrefixLength></tt:Manual><tt:DHCP>false</tt:DHCP></tt:IPv4>';
    // Passerelle et DNS d'abord : après SetNetworkInterfaces l'appareil peut changer d'IP.
    if (!cfg.dhcp && cfg.gateway != null) {
      await call('<tds:SetNetworkDefaultGateway><tds:IPv4Address>${xmlEscape(cfg.gateway!)}</tds:IPv4Address>'
          '</tds:SetNetworkDefaultGateway>');
    }
    final dns = [cfg.primaryDns, cfg.secondaryDns].whereType<String>().where((s) => s.isNotEmpty);
    if (dns.isNotEmpty) {
      await call('<tds:SetDNS><tds:FromDHCP>false</tds:FromDHCP>'
          '${dns.map((d) => '<tds:DNSManual><tt:Type>IPv4</tt:Type><tt:IPv4Address>${xmlEscape(d)}</tt:IPv4Address></tds:DNSManual>').join()}'
          '</tds:SetDNS>');
    }
    final r = await call('<tds:SetNetworkInterfaces><tds:InterfaceToken>$token</tds:InterfaceToken>'
        '<tds:NetworkInterface><tt:Enabled>true</tt:Enabled>$ipv4</tds:NetworkInterface>'
        '</tds:SetNetworkInterfaces>');
    return textAt(r, 'RebootNeeded') == 'true';
  }

  Future<void> setUserPassword(String user, String newPassword, {String level = 'Administrator'}) async {
    await call('<tds:SetUser><tds:User><tt:Username>${xmlEscape(user)}</tt:Username>'
        '<tt:Password>${xmlEscape(newPassword)}</tt:Password><tt:UserLevel>$level</tt:UserLevel>'
        '</tds:User></tds:SetUser>');
  }

  Future<void> setHostname(String name) =>
      call('<tds:SetHostname><tds:Name>${xmlEscape(name)}</tds:Name></tds:SetHostname>');

  Future<String?> hostname() async => textAt(await call('<tds:GetHostname/>'), 'HostnameInformation/Name');

  /// Adresse d'image fixe annoncée par le service média ; `null` si la caméra n'en propose pas.
  Future<Uri?> snapshotUri() async {
    final caps = await call('<tds:GetCapabilities><tds:Category>Media</tds:Category></tds:GetCapabilities>');
    final media = Uri.tryParse(textAt(caps, 'Capabilities/Media/XAddr') ?? '');
    if (media == null || media.path.isEmpty) return null;
    const ns = 'xmlns="http://www.onvif.org/ver10/media/wsdl"';
    final r = await call('<GetProfiles $ns/>', service: media);
    final profiles = r.descendantElements.where((e) => e.localName == 'Profiles' && e.getAttribute('token') != null);
    final profile =
        profiles.where((p) => findElement(p, 'VideoEncoderConfiguration') != null).firstOrNull ?? profiles.firstOrNull;
    if (profile == null) return null;
    final s = await call(
        '<GetSnapshotUri $ns><ProfileToken>${xmlEscape(profile.getAttribute('token')!)}</ProfileToken></GetSnapshotUri>',
        service: media);
    final uri = Uri.tryParse(textAt(s, 'MediaUri/Uri') ?? '');
    return uri == null || uri.path.isEmpty ? null : uri;
  }

  /// Image fixe (JPEG). Seul le chemin de [uri] est utilisé, comme dans [call].
  Future<List<int>?> snapshot(Uri uri) async {
    final r = await http.get(uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path);
    return r.ok && r.headers.contentType?.primaryType == 'image' ? r.bytes : null;
  }

  Future<void> setNtp(String server) async {
    final isIp = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(server);
    final entry = isIp
        ? '<tt:Type>IPv4</tt:Type><tt:IPv4Address>${xmlEscape(server)}</tt:IPv4Address>'
        : '<tt:Type>DNS</tt:Type><tt:DNSname>${xmlEscape(server)}</tt:DNSname>';
    await call('<tds:SetNTP><tds:FromDHCP>false</tds:FromDHCP><tds:NTPManual>$entry</tds:NTPManual></tds:SetNTP>');
    await call('<tds:SetSystemDateAndTime><tds:DateTimeType>NTP</tds:DateTimeType>'
        '<tds:DaylightSavings>false</tds:DaylightSavings></tds:SetSystemDateAndTime>');
  }

  Future<String?> reboot() async {
    final r = await call('<tds:SystemReboot/>');
    return textAt(r, 'Message');
  }

  /// Lit l'heure de la caméra (sans authentification) pour caler WS-Security.
  Future<void> syncClock() async {
    _synced = true;
    try {
      final r = await call('<tds:GetSystemDateAndTime/>', authenticate: false);
      final utc = findElement(r, 'UTCDateTime');
      if (utc == null) return;
      int n(String p) => int.tryParse(textAt(utc, p) ?? '') ?? 0;
      final cam = DateTime.utc(n('Date/Year'), n('Date/Month'), n('Date/Day'), n('Time/Hour'),
          n('Time/Minute'), n('Time/Second'));
      if (cam.year > 2000) _clockOffset = cam.difference(DateTime.now().toUtc());
    } on CameraException {
      // Pas bloquant : on garde l'heure locale.
    }
  }

  /// Envoie une requête SOAP ; retourne l'élément `Body` de la réponse.
  ///
  /// [service] : autre service que « device » (media, PTZ). Seul son chemin est utilisé, car
  /// derrière un routeur la caméra annonce une adresse injoignable.
  Future<XmlElement> call(String bodyXml, {bool authenticate = true, Uri? service}) async {
    if (authenticate && !_synced) await syncClock();
    final envelope = buildEnvelope(bodyXml,
        security: authenticate ? usernameToken(username, password, DateTime.now().toUtc().add(_clockOffset)) : '');
    final target = service ?? deviceServiceUri;
    final path = target.path.isEmpty ? '/onvif/device_service' : target.path;
    final r = await http.post(target.hasQuery ? '$path?${target.query}' : path,
        envelope,
        contentType: 'application/soap+xml');
    XmlDocument? doc;
    try {
      doc = XmlDocument.parse(r.body);
    } on XmlException {
      doc = null;
    }
    final fault = doc == null ? null : findElement(doc, 'Fault');
    if (!r.ok || fault != null) {
      final reason = fault == null
          ? null
          : (textAt(fault, 'Reason/Text') ?? findElement(fault, 'Subcode')?.innerText.trim());
      final authFail = r.statusCode == 401 || (reason ?? '').toLowerCase().contains('not authorized') ||
          (fault?.innerText.contains('NotAuthorized') ?? false);
      throw OnvifFault(
        authFail ? 'Identifiants refusés (ONVIF)' : 'Erreur ONVIF : ${reason ?? 'HTTP ${r.statusCode}'}',
        statusCode: authFail ? 401 : r.statusCode,
        body: r.body,
      );
    }
    final body = findElement(doc!, 'Body');
    if (body == null) throw OnvifFault('Réponse ONVIF sans Body', statusCode: r.statusCode, body: r.body);
    return body;
  }

  static String buildEnvelope(String body, {String security = ''}) =>
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" '
      'xmlns:tds="http://www.onvif.org/ver10/device/wsdl" xmlns:tt="http://www.onvif.org/ver10/schema">'
      '<s:Header>$security</s:Header><s:Body>$body</s:Body></s:Envelope>';

  /// En-tête WS-Security UsernameToken avec PasswordDigest = Base64(SHA1(nonce + created + password)).
  static String usernameToken(String user, String password, DateTime createdUtc, {List<int>? nonce}) {
    final n = nonce ?? List.generate(16, (_) => Random.secure().nextInt(256));
    final created = '${createdUtc.toIso8601String().split('.').first}Z';
    final digest = base64.encode(sha1.convert([...n, ...utf8.encode(created), ...utf8.encode(password)]).bytes);
    return '<Security s:mustUnderstand="1" xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">'
        '<UsernameToken><Username>${xmlEscape(user)}</Username>'
        '<Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest">$digest</Password>'
        '<Nonce EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary">${base64.encode(n)}</Nonce>'
        '<Created xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd">$created</Created>'
        '</UsernameToken></Security>';
  }
}
