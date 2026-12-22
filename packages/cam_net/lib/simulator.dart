/// Caméra simulée (ISAPI Hikvision + ONVIF) pour les tests et le mode démo.
library;

import 'dart:convert';
import 'dart:io';

import 'cam_net.dart';
import 'package:crypto/crypto.dart';

/// Tourelle simulée : dernière commande, position (pour décaler l'aperçu) et positions mémorisées.
class FakePtz {
  final moves = <PtzMove>[];
  final presets = <String, String>{'1': 'Portail', '2': 'Parking'};
  String? lastGoto;
  double _pan = 0;
  final _clock = Stopwatch();

  /// Décalage horizontal de la mire, en fraction de la largeur.
  double get pan => _pan + (moves.isEmpty ? 0 : moves.last.pan * _clock.elapsedMilliseconds / 4000);

  void move(PtzMove m) {
    _pan = pan;
    _clock
      ..reset()
      ..start();
    moves.add(m);
  }

  void goto(String id) {
    lastGoto = id;
    move(PtzMove.stop);
    _pan = (int.tryParse(id) ?? 0) / 7;
  }
}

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

  /// `null` : caméra fixe.
  FakePtz? ptz = FakePtz();

  /// Image fixe annoncée par ONVIF (`GetSnapshotUri`).
  bool onvifSnapshot = true;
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
    if (req.uri.path == '/onvifsnapshot/media_service/snapshot' && onvifSnapshot) {
      if (!_authorized(req)) {
        res.statusCode = 401;
        res.headers.add('WWW-Authenticate', 'Digest qop="auth", realm="$realm", nonce="$nonce"');
        return res.close();
      }
      res.headers.contentType = ContentType('image', 'png');
      res.add(testPattern());
      return res.close();
    }
    if (req.uri.path.startsWith('/onvif/')) return _onvif(req, body);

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
        res.add(testPattern(pan: ptz?.pan ?? 0));
      case (final method, final path) when ptz != null && path.startsWith('/ISAPI/PTZCtrl/channels/1/'):
        _isapiPtz(res, method, path.split('/').skip(5).toList(), body);
      default:
        res.statusCode = 404;
    }
    return res.close();
  }

  void _isapiPtz(HttpResponse res, String method, List<String> path, String body) {
    final ptz = this.ptz!;
    String? tag(String n) => RegExp('<$n>(.*?)</$n>').firstMatch(body)?.group(1);
    switch ((method, path)) {
      case ('GET', ['capabilities']):
        res.write('<PTZChanelCap><ContinuousPanTiltSpace><XRange><Min>-100</Min><Max>100</Max></XRange>'
            '</ContinuousPanTiltSpace><ContinuousZoomSpace><ZRange><Min>-100</Min><Max>100</Max></ZRange>'
            '</ContinuousZoomSpace><maxPresetNum>255</maxPresetNum></PTZChanelCap>');
      case ('PUT', ['continuous']):
        double v(String n) => double.parse(tag(n)!) / 100;
        ptz.move(PtzMove(pan: v('pan'), tilt: v('tilt'), zoom: v('zoom')));
        _ok(res);
      case ('GET', ['presets']):
        res.write('<PTZPresetList>${ptz.presets.entries.map((e) => '<PTZPreset><enabled>true</enabled>'
            '<id>${e.key}</id><presetName>${e.value}</presetName></PTZPreset>').join()}'
            '<PTZPreset><enabled>false</enabled><id>9</id><presetName>Vide</presetName></PTZPreset></PTZPresetList>');
      case ('PUT', ['presets', final id, 'goto']):
        ptz.goto(id);
        _ok(res);
      case ('PUT', ['presets', final id]):
        ptz.presets[id] = tag('presetName')!;
        _ok(res);
      default:
        res.statusCode = 404;
    }
  }

  /// Mire de barres de couleur (PNG 320 × 180) servie comme aperçu, décalée de [pan] largeurs.
  static List<int> testPattern({int width = 320, int height = 180, double pan = 0}) {
    const bars = [
      [235, 235, 235],
      [235, 235, 16],
      [16, 235, 235],
      [16, 235, 16],
      [235, 16, 235],
      [235, 16, 16],
      [16, 16, 235],
    ];
    final shift = (pan * width).round();
    final raw = <int>[];
    for (var y = 0; y < height; y++) {
      raw.add(0); // filtre « None »
      for (var x = 0; x < width; x++) {
        final c = y < height * 3 ~/ 4
            ? bars[((x + shift) % width) * bars.length ~/ width]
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
    } else if (body.contains('<tds:GetHostname/>')) {
      res.write(env('<tds:GetHostnameResponse><tds:HostnameInformation><tt:FromDHCP>false</tt:FromDHCP>'
          '<tt:Name>$deviceName</tt:Name></tds:HostnameInformation></tds:GetHostnameResponse>'));
    } else if (body.contains('GetCapabilities')) {
      // Adresse interne annoncée, comme derrière un routeur.
      String x(String n) => '<tt:$n><tt:XAddr>http://10.9.9.9/onvif/$n</tt:XAddr></tt:$n>';
      res.write(env('<tds:GetCapabilitiesResponse><tds:Capabilities>${x('Media')}${ptz == null ? '' : x('PTZ')}'
          '</tds:Capabilities></tds:GetCapabilitiesResponse>'));
    } else if (req.uri.path == '/onvif/Media' && body.contains('GetSnapshotUri')) {
      // Adresse volontairement injoignable : seul le chemin compte.
      res.write(env('<GetSnapshotUriResponse><MediaUri><tt:Uri>${onvifSnapshot ? 'http://10.255.255.1/onvifsnapshot/media_service/snapshot?channel=1&amp;subtype=0' : ''}'
          '</tt:Uri></MediaUri></GetSnapshotUriResponse>'));
    } else if (req.uri.path == '/onvif/Media' && body.contains('GetProfiles')) {
      res.write(env('<GetProfilesResponse><Profiles token="audio"/><Profiles token="main"><tt:PTZConfiguration '
          'token="ptz0"><tt:NodeToken>n</tt:NodeToken></tt:PTZConfiguration></Profiles></GetProfilesResponse>'));
    } else if (req.uri.path == '/onvif/PTZ' && body.contains('<ProfileToken>main</ProfileToken>')) {
      res.write(env(_onvifPtz(body)));
    } else if (body.contains('SystemReboot')) {
      rebooted = true;
      res.write(env('<tds:SystemRebootResponse><tds:Message>Rebooting</tds:Message></tds:SystemRebootResponse>'));
    } else {
      res.write(env('<tds:Response/>'));
    }
    return res.close();
  }
}

extension on FakeCamera {
  String _onvifPtz(String body) {
    final ptz = this.ptz!;
    double v(String pattern) => double.parse(RegExp(pattern).firstMatch(body)?.group(1) ?? '0');
    if (body.contains('<ContinuousMove')) {
      ptz.move(PtzMove(pan: v('PanTilt x="(.*?)"'), tilt: v('PanTilt .*?y="(.*?)"'), zoom: v('Zoom x="(.*?)"')));
    } else if (body.contains('<Stop')) {
      ptz.move(PtzMove.stop);
    } else if (body.contains('<GetPresets')) {
      return '<GetPresetsResponse>${ptz.presets.entries.map((e) => '<Preset token="${e.key}">'
          '<tt:Name>${e.value}</tt:Name></Preset>').join()}</GetPresetsResponse>';
    } else if (body.contains('<GotoPreset')) {
      ptz.goto(RegExp('<PresetToken>(.*?)</PresetToken>').firstMatch(body)!.group(1)!);
    } else if (body.contains('<SetPreset')) {
      ptz.presets['${ptz.presets.length + 1}'] = RegExp('<PresetName>(.*?)</PresetName>').firstMatch(body)!.group(1)!;
    }
    return '<Response/>';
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

/// Caméra Dahua / Imou simulée : CGI (Digest) et réponse DHDiscover.
class FakeDahuaCamera {
  FakeDahuaCamera._(this.server, this.udp, this.model);

  final HttpServer server;
  final RawDatagramSocket udp;
  final String model;
  String password = 'Initial123';

  /// `false` : pas de CGI (404), comme certaines Imou.
  bool cgi = true;

  /// `null` : caméra fixe. [ptzChannel] : premier canal, 1 ou 0 selon les firmwares.
  FakePtz? ptz;
  int ptzChannel = 1;
  bool rebooted = false;
  int initStatus = 166;
  final requests = <Uri>[];
  final config = <String, String>{
    'General.MachineName': 'Dahua 01',
    'Network.DefaultInterface': 'eth0',
    'Network.eth0.DefaultGateway': '192.168.1.1',
    'Network.eth0.DhcpEnable': 'false',
    'Network.eth0.DnsServers[0]': '8.8.8.8',
    'Network.eth0.DnsServers[1]': '8.8.4.4',
    'Network.eth0.IPAddress': '192.168.1.108',
    'Network.eth0.PhysicalAddress': '3c:ef:8c:11:22:33',
    'Network.eth0.SubnetMask': '255.255.255.0',
    'NTP.Address': 'clock.isc.org',
    'NTP.Enable': 'false',
  };
  static const realm = 'Login to 1A2B3C4D5E6F';
  static const nonce = '1234567890';

  int get port => server.port;

  static Future<FakeDahuaCamera> start(
      {int port = 0, int udpPort = 0, String host = '127.0.0.1', String model = 'IPC-HFW2431S-S-S2'}) async {
    final address = InternetAddress(host);
    final cam = FakeDahuaCamera._(
        await HttpServer.bind(address, port), await RawDatagramSocket.bind(address, udpPort), model);
    cam.server.listen(cam._handle);
    cam.udp.listen((e) {
      if (e != RawSocketEvent.read) return;
      final dg = cam.udp.receive();
      if (dg == null || DahuaDiscovery.decodeFrame(dg.data)?['method'] != 'DHDiscover.search') return;
      cam.udp.send(DahuaDiscovery.encodeFrame(cam.discoveryReply(host)), dg.address, dg.port);
    });
    return cam;
  }

  Map<String, Object?> discoveryReply(String ip) => {
        'mac': config['Network.eth0.PhysicalAddress'],
        'method': 'client.notifyDevInfo',
        'params': {
          'deviceInfo': {
            'DeviceType': model,
            'HttpPort': port,
            'Port': 37777,
            'IPv4Address': {
              'DefaultGateway': config['Network.eth0.DefaultGateway'],
              'DhcpEnable': false,
              'IPAddress': ip,
              'SubnetMask': config['Network.eth0.SubnetMask'],
            },
            'Init': initStatus,
            'MachineName': config['General.MachineName'],
            'SerialNo': '6A01234PAG00001',
            'Vendor': 'Dahua',
            'Version': '2.800.0000000.16.R',
          },
        },
      };

  Future<void> close() async {
    udp.close();
    await server.close(force: true);
  }

  Future<void> _handle(HttpRequest req) async {
    requests.add(req.uri);
    final res = req.response;
    if (req.uri.path == '/') {
      res.write('<html><head><title>WEB SERVICE</title></head></html>');
      return res.close();
    }
    if (!cgi || !req.uri.path.startsWith('/cgi-bin/')) {
      res.statusCode = 404;
      return res.close();
    }
    final p = parseAuthParams(req.headers.value(HttpHeaders.authorizationHeader) ?? 'Digest ');
    final expected = parseAuthParams(digestAuthorization(
      const {'realm': realm, 'nonce': nonce, 'qop': 'auth'},
      username: 'admin',
      password: password,
      method: req.method,
      uri: req.uri.toString(),
      nc: int.tryParse(p['nc'] ?? '', radix: 16) ?? 0,
      cnonce: p['cnonce'] ?? '',
    ));
    if (p['username'] != 'admin' || p['response'] != expected['response']) {
      res.statusCode = 401;
      res.headers.add('WWW-Authenticate', 'Digest realm="$realm", qop="auth", nonce="$nonce", opaque="abcdef"');
      return res.close();
    }
    final q = req.uri.queryParameters;
    switch ((req.uri.pathSegments.last, q['action'])) {
      case ('magicBox.cgi', 'getSystemInfo'):
        res.write('deviceType=31\r\nprocessor=SSC337DE\r\nserialNumber=6A01234PAG00001\r\n');
      case ('magicBox.cgi', 'getDeviceType'):
        res.write('type=$model\r\n');
      case ('magicBox.cgi', 'getSoftwareVersion'):
        res.write('version=2.800.0000000.16.R,build:2021-10-11\r\n');
      case ('magicBox.cgi', 'getMachineName'):
        res.write('name=${config['General.MachineName']}\r\n');
      case ('magicBox.cgi', 'getVendor'):
        res.write('vendor=Dahua\r\n');
      case ('magicBox.cgi', 'reboot'):
        rebooted = true;
        res.write('OK\r\n');
      case ('configManager.cgi', 'getConfig'):
        config.forEach((k, v) {
          if (k.startsWith('${q['name']}.')) res.write('table.$k=$v\r\n');
        });
      case ('configManager.cgi', 'setConfig'):
        q.forEach((k, v) {
          if (k != 'action') config[k] = v;
        });
        res.write('OK\r\n');
      case ('userManager.cgi', 'modifyPassword') when q['pwdOld'] == password:
        password = q['pwd']!;
        res.write('OK\r\n');
      case ('snapshot.cgi', _):
        res.headers.contentType = ContentType('image', 'png');
        res.add(FakeCamera.testPattern(pan: ptz?.pan ?? 0));
      case ('ptz.cgi', final action) when q['channel'] == '$ptzChannel':
        _ptzCgi(res, action!, q);
      default:
        res.statusCode = 400;
        res.write('Error\r\nBad Request!\r\n');
    }
    return res.close();
  }

  void _ptzCgi(HttpResponse res, String action, Map<String, String> q) {
    final ptz = this.ptz;
    if (action == 'getCurrentProtocolCaps') {
      res.write('caps.Pan=${ptz != null}\r\ncaps.Tilt=${ptz != null}\r\ncaps.Zoom=${ptz != null}\r\n');
      return;
    }
    if (ptz == null) {
      res.statusCode = 400;
      return;
    }
    if (action == 'getPresets') {
      var i = 0;
      ptz.presets.forEach((id, name) => res.write('presets[$i].Index=$id\r\npresets[${i++}].Name=$name\r\n'));
      return;
    }
    final code = q['code']!;
    final speed = int.parse(q['arg2']!) / 8;
    double axis(String plus, String minus) => code.contains(plus) ? speed : (code.contains(minus) ? -speed : 0);
    switch (code) {
      case 'GotoPreset':
        ptz.goto(q['arg2']!);
      case 'SetPreset':
        ptz.presets[q['arg2']!] = 'Preset${q['arg2']}';
      default:
        ptz.move(action == 'stop'
            ? PtzMove.stop
            : PtzMove(pan: axis('Right', 'Left'), tilt: axis('Up', 'Down'), zoom: axis('Tele', 'Wide')));
    }
    res.write('OK\r\n');
  }
}

/// Cloud Imou simulé : une caméra sur batterie endormie, une double, une hors ligne.
class FakeImouCloud {
  FakeImouCloud._(this.server);

  final HttpServer server;
  static const appId = 'lc0000000000000000';
  static const appSecret = 'app-secret-simule';

  bool asleep = true;

  /// La liste annonce la caméra en ligne alors qu'elle s'est rendormie.
  bool staleStatus = false;
  bool encrypted = false;

  /// Le premier jeton est refusé, comme s'il avait expiré.
  bool expireFirstToken = false;
  int _logins = 0;
  int _downloads = 0;
  final calls = <String>[];

  Uri get uri => Uri.parse('http://127.0.0.1:${server.port}');

  static Future<FakeImouCloud> start() async {
    final cloud = FakeImouCloud._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    cloud.server.listen(cloud._handle);
    return cloud;
  }

  Future<void> close() => server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    final body = await utf8.decoder.bind(req).join();
    final res = req.response;
    if (req.uri.path == '/photo') {
      // Déposée un peu après la réponse, comme le vrai service.
      if (_downloads++ == 0) {
        res.statusCode = 404;
      } else {
        res.add(encrypted ? [1, 2, 3, 4, 5, 6] : FakeCamera.testPattern());
      }
      return res.close();
    }
    final api = req.uri.path.replaceFirst('/openapi/', '');
    calls.add(api);
    final json = jsonDecode(body) as Map<String, Object?>;
    final system = json['system']! as Map<String, Object?>;
    final params = json['params']! as Map<String, Object?>;
    void reply(String code, [Object? data]) => res.write(jsonEncode({
          'result': {'code': code, 'msg': code == '0' ? 'ok' : 'error', 'data': data},
          'id': json['id'],
        }));
    final sign = md5.convert(utf8.encode('time:${system['time']},nonce:${system['nonce']},appSecret:$appSecret'));
    if (system['appId'] != appId || system['sign'] != '$sign') {
      reply('SN1001');
    } else if (api == 'accessToken') {
      reply('0', {'accessToken': 'At_${++_logins}', 'expireTime': 259200, 'currentDomain': '$uri'});
    } else if (params['token'] != 'At_$_logins' || (expireFirstToken && _logins == 1)) {
      reply('TK1002');
    } else {
      final id = params['deviceId'];
      switch (api) {
        case 'v2/device.detail.page':
          Map<String, Object?> device(String id, String name, String model, String status, List<String> channels) => {
                'deviceId': id,
                'deviceName': name,
                'deviceModel': model,
                'deviceStatus': status,
                'brand': 'imou',
                'channelList': [
                  for (final (i, c) in channels.indexed) {'channelId': '$i', 'channelName': c},
                ],
              };
          reply('0', {
            'deviceList': [
              device('BAT0001', 'Portail', 'IPC-B46LP', asleep && !staleStatus ? 'sleep' : 'online', ['Portail']),
              device('DUAL002', 'Jardin', 'IPC-S7XP', 'online', ['Fixe', 'Mobile']),
              device('OFF0003', 'Garage', 'IPC-C22E', 'offline', []),
            ],
          });
        case 'setDeviceCameraStatus' when params['enableType'] == 'closeDormant' && params['enable'] == true:
          asleep = false;
          reply('0');
        case 'setDeviceSnapEnhanced' when id == 'OFF0003':
          reply('DV1007');
        case 'setDeviceSnapEnhanced' when id == 'BAT0001' && asleep:
          reply('DV1030');
        case 'setDeviceSnapEnhanced':
          reply('0', {'url': '$uri/photo?sig=abc'});
        default:
          reply('OP1009');
      }
    }
    return res.close();
  }
}
