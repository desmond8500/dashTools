import 'dart:io';

import 'package:cam_net/cam_net.dart';
import 'package:test/test.dart';

import 'package:cam_net/simulator.dart';

void main() {
  late FakeCamera cam;
  setUp(() async => cam = await FakeCamera.start());
  tearDown(() => cam.close());

  DiscoveredCamera fakeDiscovered() => DiscoveredCamera(
        ip: '127.0.0.1',
        httpPort: cam.port,
        vendor: Vendor.hikvision,
        protocols: {ManagementProtocol.isapi},
      );

  group('ISAPI', () {
    test('aperçu : image PNG binaire intacte', () async {
      final conf = CameraConfigurator(fakeDiscovered(), username: 'admin', password: 'Initial123');
      final img = await conf.snapshot();
      expect(img, isNotNull);
      expect(img!.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(img, FakeCamera.testPattern());
      conf.close();
    });

    test('identifiants faux → 401', () async {
      final c = HikvisionIsapiClient.connect(Uri.parse('http://127.0.0.1:${cam.port}'), username: 'admin', password: 'bad');
      await expectLater(c.deviceInfo(), throwsA(isA<CameraException>().having((e) => e.isAuthError, 'auth', true)));
      c.close();
    });

    test('lecture et modification réseau, nom, mot de passe, reboot', () async {
      final conf = CameraConfigurator(fakeDiscovered(), username: 'admin', password: 'Initial123');
      await conf.refreshInfo();
      expect(conf.camera.model, 'DS-2CD2143G2-I');
      expect(conf.camera.mac, 'bc:ba:c2:11:22:33');

      final net = await conf.getNetwork();
      expect(net.ip, '192.168.1.64');
      expect(net.gateway, '192.168.1.1');
      final reboot = await conf.setNetwork(net.copyWith(ip: '10.10.0.20', subnetMask: '255.255.0.0', gateway: '10.10.0.1'));
      expect(reboot, isTrue);
      expect(cam.ip, '10.10.0.20');
      expect(cam.mask, '255.255.0.0');
      expect(cam.gateway, '10.10.0.1');

      await conf.setName('Entrée parking');
      expect(cam.deviceName, 'Entrée parking');

      await conf.changePassword('Nouveau#2026');
      expect(cam.password, 'Nouveau#2026');
      expect(cam.lastLoginPassword, 'Initial123');

      final conf2 = CameraConfigurator(fakeDiscovered(), username: 'admin', password: 'Nouveau#2026');
      await conf2.reboot();
      expect(cam.rebooted, isTrue);
      conf.close();
      conf2.close();
    });
  });

  group('ONVIF', () {
    test('infos, réseau, mot de passe, reboot', () async {
      final d = DiscoveredCamera(
        ip: '127.0.0.1',
        httpPort: cam.port,
        protocols: {ManagementProtocol.onvif},
        onvifXAddrs: ['http://127.0.0.1:${cam.port}/onvif/device_service'],
      );
      final bad = CameraConfigurator(d, username: 'admin', password: 'nope');
      await expectLater(bad.refreshInfo(), throwsA(isA<CameraException>().having((e) => e.isAuthError, 'auth', true)));
      bad.close();

      final conf = CameraConfigurator(d, username: 'admin', password: 'Initial123');
      expect(conf.protocol, ManagementProtocol.onvif);
      await conf.refreshInfo();
      expect(d.vendor, Vendor.honeywell);
      expect(d.model, 'HC30W45R2');
      final net = await conf.getNetwork();
      expect(net.subnetMask, '255.255.255.0');
      expect(await conf.setNetwork(net.copyWith(ip: '10.0.0.50', gateway: '10.0.0.1')), isTrue);
      expect(cam.ip, '10.0.0.50');
      expect(cam.gateway, '10.0.0.1');
      await conf.changePassword('Autre#1');
      expect(cam.password, 'Autre#1');
      conf.close();
      final conf2 = CameraConfigurator(d, username: 'admin', password: 'Autre#1');
      await conf2.reboot();
      expect(cam.rebooted, isTrue);
      conf2.close();
    });
  });

  group('Découverte', () {
    test('scan de plage + empreinte HTTP', () async {
      final scanner = RangeScanner(
        ports: [cam.port],
        fingerprinter: Fingerprinter(httpPorts: [cam.port], probeOnvif: false),
      );
      final events = await scanner.scan([IpRange.parse('127.0.0.1-3')]).toList();
      final found = events.whereType<ScanFound>().map((e) => e.camera).toList();
      expect(found, hasLength(1));
      expect(found.single.ip, '127.0.0.1');
      expect(found.single.vendor, Vendor.hikvision);
      expect(found.single.protocols, contains(ManagementProtocol.isapi));
      expect(events.whereType<ScanProgress>().last.done, 3);
    });

    test('SADP et WS-Discovery unicast avec fusion par MAC', () async {
      final sadp = await fakeUdpResponder((probe) {
        expect(probe, contains('<Types>inquiry</Types>'));
        return '<ProbeMatch><DeviceDescription>DS-2CD2043G2-I</DeviceDescription><MAC>00-40-84-aa-bb-cc</MAC>'
            '<IPv4Address>127.0.0.1</IPv4Address><HttpPort>${cam.port}</HttpPort><Activated>true</Activated></ProbeMatch>';
      });
      final ws = await fakeUdpResponder((probe) {
        expect(probe, contains('NetworkVideoTransmitter'));
        return '<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery">'
            '<e:Body><d:ProbeMatches><d:ProbeMatch><d:Scopes>onvif://www.onvif.org/name/Cam onvif://www.onvif.org/MAC/00:40:84:AA:BB:CC</d:Scopes>'
            '<d:XAddrs>http://127.0.0.1:${cam.port}/onvif/device_service</d:XAddrs></d:ProbeMatch></d:ProbeMatches></e:Body></e:Envelope>';
      });
      final service = DiscoveryService(
        sadp: SadpDiscovery(timeout: const Duration(seconds: 1), targets: [(InternetAddress.loopbackIPv4, sadp.port)], bindPort: 0),
        ws: WsDiscovery(timeout: const Duration(seconds: 1), targets: [(InternetAddress.loopbackIPv4, ws.port)]),
      );
      final last = await service.run(const DiscoveryOptions(useDahua: false)).last;
      sadp.close();
      ws.close();
      expect(last.running, isFalse);
      expect(last.cameras, hasLength(1));
      final c = last.cameras.single;
      expect(c.sources, {DiscoverySource.sadp, DiscoverySource.wsDiscovery});
      expect(c.protocols, {ManagementProtocol.isapi, ManagementProtocol.onvif});
      expect(c.vendor, Vendor.hikvision);
    });
  });
}
