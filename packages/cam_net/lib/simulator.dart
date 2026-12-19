/// Caméra simulée (ISAPI Hikvision + ONVIF) pour les tests et le mode démo.
library;

import 'dart:convert';
import 'dart:io';

import 'cam_net.dart';
import 'package:crypto/crypto.dart';

/// Serveur HTTP local simulant une caméra Hikvision (ISAPI, Digest) et ONVIF.
class FakeCamera {
  FakeCamera._(this.server);

  final HttpServer server;
  String user = 'admin';
  String password = 'Initial123';
  String ip = '192.168.1.64';
  String mask = '255.255.255.0';
  String gateway = '192.168.1.1';
  String deviceName = 'Camera 01';
  bool rebooted = false;
  String? lastLoginPassword;
  final requests = <String>[];
  static const realm = 'DS-2CD2143G2-I';
  static const nonce = 'abc123nonce';

  int get port => server.port;

  static Future<FakeCamera> start({int port = 0, String host = '127.0.0.1'}) async {
    final s = await HttpServer.bind(InternetAddress(host), port);
    final cam = FakeCamera._(s);
    s.listen(cam._handle);
    return cam;
  }

  Future<void> close() => server.close(force: true);

  bool _authorized(HttpRequest req) {
    final h = req.headers.value(HttpHeaders.authorizationHeader);
    if (h == null || !h.startsWith('Digest ')) return false;
    final p = parseAuthParams(h);
    String md5s(String s) => md5.convert(utf8.encode(s)).toString();
    final ha1 = md5s('${p['username']}:$realm:$password');
    final ha2 = md5s('${req.method}:${p['uri']}');
    final expected = md5s('$ha1:$nonce:${p['nc']}:${p['cnonce']}:auth:$ha2');
    return p['username'] == user && p['response'] == expected && p['uri'] == req.uri.toString();
  }

  Future<void> _handle(HttpRequest req) async {
    final body = await utf8.decoder.bind(req).join();
    requests.add('${req.method} ${req.uri.path}');
    final res = req.response;
    res.headers.set(HttpHeaders.serverHeader, 'App-webs/');

    if (req.uri.path == '/') {
      res.write('<html><script src="doc/page/login.asp"></script></html>');
      return res.close();
    }
    if (req.uri.path == '/onvif/device_service') return _onvif(req, body);

    if (!_authorized(req)) {
      res.statusCode = 401;
      res.headers.add('WWW-Authenticate', 'Digest qop="auth", realm="$realm", nonce="$nonce", stale="FALSE"');
      return res.close();
    }
    const ns = 'xmlns="http://www.hikvision.com/ver20/XMLSchema"';
    switch ((req.method, req.uri.path)) {
      case ('GET', '/ISAPI/System/deviceInfo'):
        res.write('<?xml version="1.0" encoding="UTF-8"?><DeviceInfo version="2.0" $ns>'
            '<deviceName>$deviceName</deviceName><deviceID>x</deviceID><model>DS-2CD2143G2-I</model>'
            '<serialNumber>DS-2CD2143G2-I20231010AAWRJ12345678</serialNumber>'
            '<macAddress>bc:ba:c2:11:22:33</macAddress><firmwareVersion>V5.7.3</firmwareVersion>'
            '<deviceType>IPCamera</deviceType></DeviceInfo>');
      case ('PUT', '/ISAPI/System/deviceInfo'):
        deviceName = RegExp(r'<deviceName>(.*?)</deviceName>').firstMatch(body)!.group(1)!;
        _ok(res);
      case ('GET', '/ISAPI/System/Network/interfaces/1/ipAddress'):
        res.write('<IPAddress version="2.0" $ns><ipVersion>dual</ipVersion><addressingType>static</addressingType>'
            '<ipAddress>$ip</ipAddress><subnetMask>$mask</subnetMask>'
            '<DefaultGateway><ipAddress>$gateway</ipAddress></DefaultGateway>'
            '<PrimaryDNS><ipAddress>8.8.8.8</ipAddress></PrimaryDNS></IPAddress>');
      case ('PUT', '/ISAPI/System/Network/interfaces/1/ipAddress'):
        ip = RegExp(r'<ipAddress>(.*?)</ipAddress>').firstMatch(body)!.group(1)!;
        mask = RegExp(r'<subnetMask>(.*?)</subnetMask>').firstMatch(body)!.group(1)!;
        gateway = RegExp(r'<DefaultGateway><ipAddress>(.*?)</ipAddress>').firstMatch(body)!.group(1)!;
        _ok(res, code: 7, text: 'Reboot Required');
      case ('GET', '/ISAPI/Security/users'):
        res.write('<UserList version="2.0" $ns><User><id>1</id><userName>admin</userName>'
            '<userLevel>Administrator</userLevel></User></UserList>');
      case ('PUT', '/ISAPI/Security/users/1'):
        lastLoginPassword = RegExp(r'<loginPassword>(.*?)</loginPassword>').firstMatch(body)?.group(1);
        password = RegExp(r'<password>(.*?)</password>').firstMatch(body)!.group(1)!;
        _ok(res);
      case ('PUT', '/ISAPI/System/reboot'):
        rebooted = true;
        _ok(res);
      case ('GET', '/ISAPI/Streaming/channels/101/picture'):
        res.headers.contentType = ContentType('image', 'png');
        res.add(testPattern());
      default:
        res.statusCode = 404;
    }
    return res.close();
  }

  /// Mire de barres de couleur (PNG 320 × 180) servie comme aperçu.
  static List<int> testPattern({int width = 320, int height = 180}) {
    const bars = [
      [235, 235, 235],
      [235, 235, 16],
      [16, 235, 235],
      [16, 235, 16],
      [235, 16, 235],
      [235, 16, 16],
      [16, 16, 235],
    ];
    final raw = <int>[];
    for (var y = 0; y < height; y++) {
      raw.add(0); // filtre « None »
      for (var x = 0; x < width; x++) {
        final c = y < height * 3 ~/ 4
            ? bars[x * bars.length ~/ width]
            : [16 + (x * 219 ~/ width), 16 + (x * 219 ~/ width), 16 + (x * 219 ~/ width)];
        raw.addAll(c);
      }
    }
    List<int> u32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
    List<int> chunk(String type, List<int> data) {
      final td = [...ascii.encode(type), ...data];
      return [...u32(data.length), ...td, ...u32(_crc32(td))];
    }

    return [
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      ...chunk('IHDR', [...u32(width), ...u32(height), 8, 2, 0, 0, 0]),
      ...chunk('IDAT', zlib.encode(raw)),
      ...chunk('IEND', const []),
    ];
  }

  static int _crc32(List<int> data) {
    var c = 0xFFFFFFFF;
    for (final b in data) {
      c ^= b;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
    }
    return c ^ 0xFFFFFFFF;
  }

  void _ok(HttpResponse res, {int code = 1, String text = 'OK'}) {
    res.write('<ResponseStatus version="2.0"><requestURL>/</requestURL><statusCode>$code</statusCode>'
        '<statusString>$text</statusString><subStatusCode>ok</subStatusCode></ResponseStatus>');
  }

  /// ONVIF minimal : vérifie le UsernameToken digest.
  Future<void> _onvif(HttpRequest req, String body) async {
    final res = req.response;
    res.headers.contentType = ContentType('application', 'soap+xml', charset: 'utf-8');
    String env(String b) => '<?xml version="1.0"?><s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" '
        'xmlns:tds="http://www.onvif.org/ver10/device/wsdl" xmlns:tt="http://www.onvif.org/ver10/schema">'
        '<s:Body>$b</s:Body></s:Envelope>';
    if (body.contains('GetSystemDateAndTime')) {
      final n = DateTime.now().toUtc();
      res.write(env('<tds:GetSystemDateAndTimeResponse><tds:SystemDateAndTime><tt:UTCDateTime>'
          '<tt:Time><tt:Hour>${n.hour}</tt:Hour><tt:Minute>${n.minute}</tt:Minute><tt:Second>${n.second}</tt:Second></tt:Time>'
          '<tt:Date><tt:Year>${n.year}</tt:Year><tt:Month>${n.month}</tt:Month><tt:Day>${n.day}</tt:Day></tt:Date>'
          '</tt:UTCDateTime></tds:SystemDateAndTime></tds:GetSystemDateAndTimeResponse>'));
      return res.close();
    }
    final nonceB64 = RegExp(r'<Nonce[^>]*>(.*?)</Nonce>').firstMatch(body)?.group(1);
    final created = RegExp(r'<Created[^>]*>(.*?)</Created>').firstMatch(body)?.group(1);
    final digest = RegExp(r'<Password[^>]*>(.*?)</Password>').firstMatch(body)?.group(1);
    final expected = nonceB64 == null || created == null
        ? null
        : base64.encode(sha1.convert([...base64.decode(nonceB64), ...utf8.encode(created), ...utf8.encode(password)]).bytes);
    if (digest == null || digest != expected) {
      res.statusCode = 400;
      res.write(env('<s:Fault><s:Code><s:Value>s:Sender</s:Value><s:Subcode><s:Value>ter:NotAuthorized</s:Value>'
          '</s:Subcode></s:Code><s:Reason><s:Text xml:lang="en">Sender not Authorized</s:Text></s:Reason></s:Fault>'));
      return res.close();
    }
    if (body.contains('GetDeviceInformation')) {
      res.write(env('<tds:GetDeviceInformationResponse><tds:Manufacturer>Honeywell</tds:Manufacturer>'
          '<tds:Model>HC30W45R2</tds:Model><tds:FirmwareVersion>V5.5.0</tds:FirmwareVersion>'
          '<tds:SerialNumber>H123</tds:SerialNumber><tds:HardwareId>88</tds:HardwareId></tds:GetDeviceInformationResponse>'));
    } else if (body.contains('GetNetworkInterfaces')) {
      res.write(env('<tds:GetNetworkInterfacesResponse><tds:NetworkInterfaces token="eth0"><tt:Enabled>true</tt:Enabled>'
          '<tt:Info><tt:Name>eth0</tt:Name><tt:HwAddress>00:40:84:aa:bb:cc</tt:HwAddress></tt:Info>'
          '<tt:IPv4><tt:Enabled>true</tt:Enabled><tt:Config><tt:Manual><tt:Address>$ip</tt:Address>'
          '<tt:PrefixLength>24</tt:PrefixLength></tt:Manual><tt:DHCP>false</tt:DHCP></tt:Config></tt:IPv4>'
          '</tds:NetworkInterfaces></tds:GetNetworkInterfacesResponse>'));
    } else if (body.contains('SetNetworkInterfaces')) {
      ip = RegExp(r'<tt:Address>(.*?)</tt:Address>').firstMatch(body)!.group(1)!;
      res.write(env('<tds:SetNetworkInterfacesResponse><tds:RebootNeeded>true</tds:RebootNeeded></tds:SetNetworkInterfacesResponse>'));
    } else if (body.contains('SetNetworkDefaultGateway')) {
      gateway = RegExp(r'<tds:IPv4Address>(.*?)</tds:IPv4Address>').firstMatch(body)!.group(1)!;
      res.write(env('<tds:SetNetworkDefaultGatewayResponse/>'));
    } else if (body.contains('GetNetworkDefaultGateway')) {
      res.write(env('<tds:GetNetworkDefaultGatewayResponse><tds:NetworkGateway><tt:IPv4Address>$gateway</tt:IPv4Address>'
          '</tds:NetworkGateway></tds:GetNetworkDefaultGatewayResponse>'));
    } else if (body.contains('SetUser')) {
      password = RegExp(r'<tt:Password>(.*?)</tt:Password>').firstMatch(body)!.group(1)!;
      res.write(env('<tds:SetUserResponse/>'));
    } else if (body.contains('SystemReboot')) {
      rebooted = true;
      res.write(env('<tds:SystemRebootResponse><tds:Message>Rebooting</tds:Message></tds:SystemRebootResponse>'));
    } else {
      res.write(env('<tds:Response/>'));
    }
    return res.close();
  }
}

/// Faux répondeur UDP (SADP ou WS-Discovery) sur 127.0.0.1.
Future<RawDatagramSocket> fakeUdpResponder(String Function(String probe) reply) async {
  final s = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((e) {
    if (e != RawSocketEvent.read) return;
    final dg = s.receive();
    if (dg == null) return;
    s.send(utf8.encode(reply(utf8.decode(dg.data))), dg.address, dg.port);
  });
  return s;
}
