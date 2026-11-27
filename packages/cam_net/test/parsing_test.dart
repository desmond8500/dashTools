import 'package:cam_net/cam_net.dart';
import 'package:test/test.dart';

void main() {
  group('IpRange', () {
    test('CIDR /24 exclut réseau et broadcast', () {
      final r = IpRange.parse('192.168.1.77/24');
      expect(r.length, 254);
      expect(r.addresses.first, '192.168.1.1');
      expect(r.addresses.last, '192.168.1.254');
    });
    test('plage complète et abrégée', () {
      expect(IpRange.parse('10.0.0.5-10.0.0.9').length, 5);
      expect(IpRange.parse('10.0.0.5-9').addresses.toList(), ['10.0.0.5', '10.0.0.6', '10.0.0.7', '10.0.0.8', '10.0.0.9']);
      expect(IpRange.parse('172.16.0.0/30').addresses.toList(), ['172.16.0.1', '172.16.0.2']);
      expect(IpRange.parse('172.16.0.4').length, 1);
    });
    test('liste et limites', () {
      expect(IpRange.parseList('10.0.0.1-3, 10.0.1.0/29\n10.0.2.9').fold<int>(0, (n, r) => n + r.length), 3 + 6 + 1);
      expect(() => IpRange.parseList('10.0.0.0/8'), throwsFormatException);
      expect(() => IpRange.parse('10.0.0.300'), throwsFormatException);
      expect(() => IpRange.parse('10.0.0.9-3'), throwsFormatException);
    });
    test('masques', () {
      expect(NetworkConfig.maskToPrefix('255.255.255.0'), 24);
      expect(NetworkConfig.prefixToMask(22), '255.255.252.0');
    });
  });

  group('Vendor', () {
    test('reconnaissance des marques', () {
      expect(Vendor.fromText('DS-2CD2143G2-I'), Vendor.hikvision);
      expect(Vendor.fromText('App-webs/'), Vendor.hikvision);
      expect(Vendor.fromText('HC30W45R2'), Vendor.honeywell);
      expect(Vendor.fromText('Honeywell HBD2PER1'), Vendor.honeywell);
      expect(Vendor.fromText('AXIS P3245'), Vendor.unknown);
    });
  });

  group('SADP', () {
    test('analyse ProbeMatch', () {
      const xml = '<?xml version="1.0" encoding="UTF-8"?><ProbeMatch><Uuid>X</Uuid><Types>inquiry</Types>'
          '<DeviceType>139</DeviceType><DeviceDescription>DS-2CD2043G2-I</DeviceDescription>'
          '<DeviceSN>DS-2CD2043G2-I20220101AAWRF12345678</DeviceSN><CommandPort>8000</CommandPort>'
          '<HttpPort>80</HttpPort><MAC>bc-ba-c2-01-02-03</MAC><IPv4Address>192.0.0.64</IPv4Address>'
          '<IPv4SubnetMask>255.255.255.0</IPv4SubnetMask><IPv4Gateway>192.0.0.1</IPv4Gateway>'
          '<DHCP>false</DHCP><SoftwareVersion>V5.7.1build 220101</SoftwareVersion>'
          '<Activated>false</Activated></ProbeMatch>';
      final c = SadpDiscovery.parseResponse(xml)!;
      expect(c.ip, '192.0.0.64');
      expect(c.vendor, Vendor.hikvision);
      expect(c.activated, isFalse);
      expect(c.sdkPort, 8000);
      expect(c.normalizedMac, 'bcbac2010203');
      expect(SadpDiscovery.parseResponse('<Probe/>'), isNull);
      expect(SadpDiscovery.parseResponse('garbage'), isNull);
    });
  });

  group('WS-Discovery', () {
    test('analyse ProbeMatches et scopes', () {
      const xml = '<?xml version="1.0"?><env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope" '
          'xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery"><env:Body><d:ProbeMatches><d:ProbeMatch>'
          '<d:Scopes>onvif://www.onvif.org/type/video_encoder onvif://www.onvif.org/name/HONEYWELL '
          'onvif://www.onvif.org/hardware/HC30W45R2 onvif://www.onvif.org/MAC/00:40:84:aa:bb:cc</d:Scopes>'
          '<d:XAddrs>http://10.1.2.3/onvif/device_service http://[fe80::1]/onvif/device_service</d:XAddrs>'
          '</d:ProbeMatch></d:ProbeMatches></env:Body></env:Envelope>';
      final [c] = WsDiscovery.parseResponse(xml);
      expect(c.ip, '10.1.2.3');
      expect(c.vendor, Vendor.honeywell);
      expect(c.model, 'HC30W45R2');
      expect(c.mac, '00:40:84:aa:bb:cc');
      expect(c.httpPort, 80);
    });
  });

  group('Authentification', () {
    test('Digest RFC 2617', () {
      final h = digestAuthorization(
        {'realm': 'testrealm@host.com', 'nonce': 'dcd98b7102dd2f0e8b11d0f600bfb0c093', 'qop': 'auth,auth-int', 'opaque': '5ccc069c403ebaf9f0171e9517f40e41'},
        username: 'Mufasa',
        password: 'Circle Of Life',
        method: 'GET',
        uri: '/dir/index.html',
        nc: 1,
        cnonce: '0a4f113b',
      );
      expect(h, contains('response="6629fae49393a05397450978507c4ef1"'));
      expect(h, contains('nc=00000001'));
    });
    test('WS-Security UsernameToken', () {
      final t = OnvifClient.usernameToken('admin', 'pass', DateTime.utc(2026, 1, 2, 3, 4, 5), nonce: List.filled(16, 1));
      expect(t, contains('<Created xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd">2026-01-02T03:04:05Z</Created>'));
      expect(t, contains('<Nonce'));
    });
  });
}
