import 'dart:async';

import 'package:cam_net/cam_net.dart';
import 'package:cam_net/simulator.dart';
import 'package:test/test.dart';

/// Pilote qui note les commandes et peut échouer ou tarder.
class _Driver extends PtzDriver {
  _Driver() : super(panTilt: true, zoom: true);
  final log = <PtzMove>[];
  int failures = 0;
  Completer<void>? gate;

  @override
  Future<void> move(PtzMove m) async {
    log.add(m);
    await gate?.future;
    if (failures > 0) {
      failures--;
      throw CameraException('panne');
    }
  }

  @override
  Future<List<PtzPreset>> presets() async => const [];
  @override
  Future<void> gotoPreset(PtzPreset p) async {}
  @override
  Future<void> addPreset(String name) async {}
}

void main() {
  const right = PtzMove(pan: 0.5);

  group('ordre des commandes', () {
    test('bouton relâché avant la réponse : l\'arrêt part après le départ', () async {
      final d = _Driver()..gate = Completer();
      final c = PtzController(d);
      c.move(right);
      final stopped = c.stop();
      expect(d.log, [right]);
      d.gate!.complete();
      await stopped;
      expect(d.log, [right, PtzMove.stop]);
      await c.stop(); // déjà arrêtée : rien à envoyer
      expect(d.log, hasLength(2));
    });

    test('départ en erreur : arrêt envoyé quand même, une seule erreur signalée', () async {
      final d = _Driver()..failures = 2;
      final errors = <CameraException>[];
      final c = PtzController(d, retryDelay: Duration.zero)..onError = errors.add;
      c.move(right);
      await c.stop();
      expect(d.log, [right, PtzMove.stop, PtzMove.stop]);
      expect(errors, hasLength(1));
    });

    test('arrêt impossible : trois essais puis abandon', () async {
      final d = _Driver();
      final c = PtzController(d, retryDelay: Duration.zero);
      c.move(right);
      await Future<void>.delayed(Duration.zero);
      d.failures = 99;
      await c.stop();
      expect(d.log.where((m) => m.isStop), hasLength(3));
    });
  });

  /// Même parcours pour chaque protocole.
  Future<void> scenario(DiscoveredCamera cam, FakePtz sim) async {
    final conf = CameraConfigurator(cam, username: 'admin', password: 'Initial123');
    final ptz = (await conf.ptz())!;
    expect((ptz.driver.panTilt, ptz.driver.zoom), (true, true));
    ptz.onError = (e) => fail('$e');
    for (final m in const [PtzMove(pan: -0.5, tilt: 0.5), PtzMove(tilt: -1), PtzMove(zoom: 0.5)]) {
      ptz.move(m);
      await ptz.stop();
      expect(sim.moves.reversed.take(2).toList().reversed, [m, PtzMove.stop]);
    }
    final presets = await ptz.driver.presets();
    expect(presets.map((p) => (p.id, p.name)), [('1', 'Portail'), ('2', 'Parking')]);
    await ptz.driver.gotoPreset(presets.last);
    expect(sim.lastGoto, '2');
    await ptz.driver.addPreset('Quai <A>');
    expect(sim.presets.keys, ['1', '2', '3']);
    if (ptz.driver.namedPresets) expect((await ptz.driver.presets()).last.name, 'Quai <A>');

    // Fiche fermée bouton enfoncé : la caméra s'arrête.
    ptz.move(right);
    conf.close();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(sim.moves.last, PtzMove.stop);
    expect(sim.moves[sim.moves.length - 2], right);
  }

  for (final protocol in [ManagementProtocol.isapi, ManagementProtocol.onvif]) {
    group(protocol.name, () {
      late FakeCamera sim;
      setUp(() async => sim = await FakeCamera.start());
      tearDown(() => sim.close());
      DiscoveredCamera cam() => DiscoveredCamera(ip: '127.0.0.1', httpPort: sim.port, protocols: {protocol});

      test('mouvements et positions', () => scenario(cam(), sim.ptz!));

      test('caméra fixe', () async {
        sim.ptz = null;
        final conf = CameraConfigurator(cam(), username: 'admin', password: 'Initial123');
        expect(await conf.ptz(), isNull);
        conf.close();
      });
    });
  }

  for (final channel in [1, 0]) {
    test('dahuaCgi, premier canal $channel', () async {
      final sim = await FakeDahuaCamera.start();
      addTearDown(sim.close);
      sim.ptzChannel = channel;
      final cam = DiscoveredCamera(ip: '127.0.0.1', httpPort: sim.port, vendor: Vendor.dahua);
      final fixed = CameraConfigurator(cam, username: 'admin', password: 'Initial123');
      expect(await fixed.ptz(), isNull);
      fixed.close();
      sim.ptz = FakePtz();
      await scenario(cam, sim.ptz!);
      final diagonal = sim.requests.firstWhere((u) => u.queryParameters['code'] == 'LeftUp').queryParameters;
      expect((diagonal['arg1'], diagonal['arg2']), ('4', '4'));
    });
  }

  test('nom affichable : ni nom d\'usine, ni marque et modèle répétés', () {
    String? name(String? n) =>
        DiscoveredCamera(ip: '10.0.0.1', vendor: Vendor.hikvision, model: 'DS-2CD2043G2-I', name: n).displayName;
    expect(name('Entrée parking'), 'Entrée parking');
    expect(name('Hikvision entrée'), 'Hikvision entrée');
    for (final n in [null, ' ', 'IP CAMERA', 'HIKVISION DS-2CD2043G2-I', 'DS-2CD2043G2-I']) {
      expect(name(n), isNull, reason: '$n');
    }
    final cam = DiscoveredCamera(ip: '10.0.0.1', vendor: Vendor.dahua, name: 'Dahua')
      ..mergeFrom(DiscoveredCamera(ip: '10.0.0.1', name: 'Quai'));
    expect(cam.name, 'Quai');
  });
}
