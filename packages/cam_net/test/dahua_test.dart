import 'dart:io';

import 'package:cam_net/cam_net.dart';
import 'package:cam_net/simulator.dart';
import 'package:test/test.dart';

void main() {
  test('marques : Imou, Dahua et modèles voisins', () {
    for (final (text, vendor) in [
      ('IMOU', Vendor.imou),
      ('Dahua IPC-C22E', Vendor.imou),
      ('IPC-G26EP', Vendor.imou),
      ('IPC-TA32CP-L', Vendor.imou),
      ('IPC-S7XEN-10M0WED', Vendor.imou),
      ('IPC-HFW2431S-S-S2', Vendor.dahua),
      ('DH-IPC-HDBW2431E-S', Vendor.dahua),
      ('DHI-NVR4104HS-4KS2', Vendor.dahua),
      ('SD49225XA-HNR', Vendor.dahua),
      ('onvif://www.onvif.org/name/Dahua', Vendor.dahua),
      ('Honeywell IPC-HFW2431S', Vendor.honeywell),
      ('HFD6GR1', Vendor.honeywell),
      ('HFW2 hikvision', Vendor.hikvision),
      ('DS-7608NI-K2', Vendor.hikvision),
      ('IPC-T221H', Vendor.unknown), // HiLook (Hikvision), pas Imou
    ]) {
      expect(Vendor.fromText(text), vendor, reason: text);
    }
  });

  test('trame DHDiscover', () {
    final probe = DahuaDiscovery.buildProbe();
    final n = probe.length - 32;
    expect(probe.sublist(0, 32), [
      0x20, 0, 0, 0, 0x44, 0x48, 0x49, 0x50, 0, 0, 0, 0, 0, 0, 0, 0, //
      n, 0, 0, 0, 0, 0, 0, 0, n, 0, 0, 0, 0, 0, 0, 0,
    ]);
    expect(DahuaDiscovery.decodeFrame(probe)?['method'], 'DHDiscover.search');
    expect(DahuaDiscovery.decodeFrame([...probe, 0, 0x0A]), isNotNull);
    expect(DahuaDiscovery.decodeFrame([1, 2, 3]), isNull);
    expect(DahuaDiscovery.parseResponse(probe), isNull);
  });

  group('caméra simulée', () {
    late FakeDahuaCamera cam;
    Future<void> start(String model) async {
      cam = await FakeDahuaCamera.start(model: model);
      addTearDown(cam.close);
    }

    DiscoveredCamera device(Vendor v, Set<ManagementProtocol> p) =>
        DiscoveredCamera(ip: '127.0.0.1', httpPort: cam.port, vendor: v, protocols: p);

    test('recherche DHDiscover, y compris caméra à initialiser', () async {
      await start('IPC-C22E');
      cam.initStatus = 165;
      final service = DiscoveryService(
        dahua: DahuaDiscovery(
            timeout: const Duration(milliseconds: 500), targets: [(InternetAddress.loopbackIPv4, cam.udp.port)]),
      );
      final last = await service.run(const DiscoveryOptions(useSadp: false, useOnvifMulticast: false)).last;
      final c = last.cameras.single;
      expect(c.vendor, Vendor.imou);
      expect(c.model, 'IPC-C22E');
      expect(c.activated, isFalse);
      expect(c.subnetMask, '255.255.255.0');
      expect(c.sources, {DiscoverySource.dahua});
    });

    for (final (model, vendor) in [('IPC-HFW2431S-S-S2', Vendor.dahua), ('IPC-G26EP', Vendor.imou)]) {
      test('scan de plage : ${vendor.label}', () async {
        await start(model);
        final scanner = RangeScanner(
          ports: [cam.port],
          fingerprinter: Fingerprinter(httpPorts: [cam.port], probeOnvif: false, dahuaPort: cam.udp.port),
        );
        final events = await scanner.scan([IpRange.parse('127.0.0.1')]).toList();
        final c = events.whereType<ScanFound>().single.camera;
        expect(c.vendor, vendor);
        expect(c.model, model);
        expect(c.protocols, {ManagementProtocol.dahuaCgi});
      });
    }

    test('scan sans réponse DHDiscover : Dahua par le CGI', () async {
      await start('x');
      final c = await Fingerprinter(
        httpPorts: [cam.port],
        probeOnvif: false,
        dahuaPort: 9,
        onvifTimeout: const Duration(milliseconds: 100),
      ).identify('127.0.0.1', {cam.port});
      expect(c!.vendor, Vendor.dahua);
    });

    test('CGI : infos, réseau, nom, NTP, aperçu, mot de passe, redémarrage', () async {
      await start('IPC-HFW2431S-S-S2');
      final conf = CameraConfigurator(device(Vendor.dahua, {}), username: 'admin', password: 'Initial123');
      expect(conf.protocol, ManagementProtocol.dahuaCgi);
      await conf.refreshInfo();
      expect(conf.camera.model, 'IPC-HFW2431S-S-S2');
      expect(conf.camera.mac, '3c:ef:8c:11:22:33');
      expect(conf.camera.name, 'Dahua 01');

      final net = await conf.getNetwork();
      expect(net.ip, '192.168.1.108');
      expect(net.secondaryDns, '8.8.4.4');
      await conf.setNetwork(net.copyWith(ip: '10.0.0.8', gateway: '10.0.0.1', primaryDns: '1.1.1.1'));
      expect(cam.config['Network.eth0.IPAddress'], '10.0.0.8');
      expect(cam.config['Network.eth0.DefaultGateway'], '10.0.0.1');
      expect(cam.config['Network.eth0.DnsServers[0]'], '1.1.1.1');

      await conf.setName('Entrée & parking');
      expect(cam.config['General.MachineName'], 'Entrée & parking');
      await conf.setNtp('pool.ntp.org');
      expect(cam.config['NTP.Address'], 'pool.ntp.org');
      expect(cam.config['NTP.Enable'], 'true');
      expect(await conf.snapshot(), FakeCamera.testPattern());
      await conf.changePassword('Nou+veau#1=%');
      expect(cam.password, 'Nou+veau#1=%');
      conf.close();

      final conf2 = CameraConfigurator(device(Vendor.dahua, {}), username: 'admin', password: 'Nou+veau#1=%');
      await conf2.reboot();
      expect(cam.rebooted, isTrue);
      conf2.close();
    });

    test('mauvais mot de passe : une seule tentative, sans repli', () async {
      await start('IPC-C22E');
      final conf = CameraConfigurator(device(Vendor.imou, {}), username: 'admin', password: 'faux');
      await expectLater(conf.refreshInfo(), throwsA(isA<CameraException>().having((e) => e.isAuthError, 'auth', true)));
      expect(cam.requests, hasLength(2)); // défi Digest puis essai
      conf.close();
    });

    test('Imou : ONVIF si annoncé, sinon repli quand le CGI est absent', () async {
      await start('IPC-C22E');
      expect(
        CameraConfigurator.defaultProtocol(
            device(Vendor.imou, {ManagementProtocol.dahuaCgi, ManagementProtocol.onvif})),
        ManagementProtocol.onvif,
      );
      cam.cgi = false;
      final onvif = await FakeCamera.start();
      addTearDown(onvif.close);
      final d = device(Vendor.imou, {})..onvifXAddrs = ['http://127.0.0.1:${onvif.port}/onvif/device_service'];
      final conf = CameraConfigurator(d, username: 'admin', password: 'Initial123');
      expect(conf.protocol, ManagementProtocol.dahuaCgi);
      await conf.refreshInfo();
      expect(conf.protocol, ManagementProtocol.onvif);
      expect(await conf.snapshot(), FakeCamera.testPattern(), reason: 'image par ONVIF');
      conf.close();

      // Sans image ONVIF ni CGI : pas d'aperçu, puis snapshot.cgi s'il existe.
      onvif.onvifSnapshot = false;
      final conf2 = CameraConfigurator(d,
          username: 'admin', password: 'Initial123', protocol: ManagementProtocol.onvif);
      expect(await conf2.snapshot(), isNull);
      cam.cgi = true;
      expect(await conf2.snapshot(), FakeCamera.testPattern());
      conf2.close();
    });

    test('erreur réseau : le mot de passe ne figure pas dans le message', () async {
      await start('x');
      final client = DahuaCgiClient.connect(Uri.parse('http://127.0.0.1:1'), username: 'admin', password: 'a');
      await expectLater(
        client.changePassword(newPassword: 'SECRET99', currentPassword: 'a'),
        throwsA(isA<CameraException>().having((e) => '$e', 'message', isNot(contains('SECRET99')))),
      );
      client.close();
    });
  });
}
