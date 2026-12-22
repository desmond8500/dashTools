import 'dart:io';

import 'package:cam_net/cam_net.dart';
import 'package:cam_net/simulator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';

void main() {
  test('règle de mot de passe', () {
    expect(passwordIssue('court'), isNotNull);
    expect(passwordIssue('abcdefgh'), isNotNull);
    expect(passwordIssue('abcd1234'), isNull);
    expect(passwordIssue('abcd1234abcd1234abcd'), isNotNull);
    expect(passwordIssue('abcd1234abcd1234abcd', vendor: Vendor.dahua), isNull);
    expect(passwordIssue('abcd&1234', vendor: Vendor.imou), isNotNull);
  });

  testWidgets('plage invalide affiche une erreur', (tester) async {
    final c = DiscoveryController()..useSadp = false..useOnvif = false..useDahua = false;
    c.rangesText = '10.0.0.999';
    await tester.pumpWidget(MaterialApp(home: DiscoveryPage(controller: c)));
    await tester.enterText(find.byKey(const Key('ranges')), '10.0.0.999');
    await tester.tap(find.byKey(const Key('search')));
    await tester.pump();
    expect(find.textContaining('invalide'), findsOneWidget);
  });

  testWidgets('filtres : les quatre fabricants, cochés par défaut', (tester) async {
    final c = DiscoveryController();
    await tester.binding.setSurfaceSize(const Size(500, 1400));
    await tester.pumpWidget(MaterialApp(home: DiscoveryPage(controller: c)));
    for (final v in ['Hikvision', 'Honeywell', 'Dahua', 'Imou']) {
      expect(find.widgetWithText(CheckboxListTile, v), findsOneWidget);
    }
    expect(c.vendors, Vendor.brands.toSet());
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Imou'));
    expect(c.vendors, isNot(contains(Vendor.imou)));
  });

  testWidgets('fiche Imou en fenêtre étroite : aide au mot de passe et protocoles', (tester) async {
    final cam = DiscoveredCamera(ip: '10.0.0.5', vendor: Vendor.imou, activated: false);
    await tester.binding.setSurfaceSize(const Size(360, 1400));
    await tester.pumpWidget(MaterialApp(home: CameraDetailPage(camera: cam)));
    expect(find.textContaining('code de sécurité'), findsOneWidget);
    expect(find.textContaining('Imou Life ou'), findsOneWidget);
    expect(find.text('CGI Dahua'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('connexion ISAPI et changement d\'IP sur caméra simulée', (tester) async {
    HttpOverrides.global = null; // vraies sockets vers la caméra simulée locale
    final sim = (await tester.runAsync(FakeCamera.start))!;
    final cam = DiscoveredCamera(
      ip: '127.0.0.1',
      httpPort: sim.port,
      vendor: Vendor.hikvision,
      protocols: {ManagementProtocol.isapi},
    );
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    await tester.pumpWidget(MaterialApp(home: CameraDetailPage(camera: cam)));
    await tester.enterText(find.byKey(const Key('password')), 'Initial123');
    await tester.tap(find.byKey(const Key('connect')));
    for (var i = 0; i < 20 && find.byKey(const Key('ip')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('DS-2CD2143G2-I'), findsOneWidget);
    expect(find.text('192.168.1.64'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ip')), '192.168.1.80');
    await tester.tap(find.byKey(const Key('applyNetwork')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmer'));
    for (var i = 0; i < 20 && sim.ip != '192.168.1.80'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(sim.ip, '192.168.1.80');
    await tester.runAsync(sim.close);
  });

  testWidgets('panneau caméra : connexion, aperçu, onglets et enregistrement du nom', (tester) async {
    HttpOverrides.global = null;
    final sim = (await tester.runAsync(FakeCamera.start))!;
    final cam = DiscoveredCamera(
      ip: '127.0.0.1',
      httpPort: sim.port,
      vendor: Vendor.hikvision,
      protocols: {ManagementProtocol.isapi},
    );
    await tester.binding.setSurfaceSize(const Size(700, 1400));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CameraPanel(camera: cam))));
    await tester.enterText(find.byKey(const Key('panelPassword')), 'Initial123');
    await tester.tap(find.byKey(const Key('panelConnect')));
    for (var i = 0; i < 40 && find.text('DIRECT').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('DIRECT'), findsOneWidget);
    expect(find.text('Hikvision · DS-2CD2143G2-I'), findsOneWidget);

    await tester.tap(find.byKey(const Key('panelTab1')));
    await tester.pump();
    expect(find.text('Activer le DHCP'), findsOneWidget);
    expect(find.text('bc:ba:c2:11:22:33'), findsOneWidget);

    await tester.tap(find.byKey(const Key('panelTab0')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Entrée principale');
    await tester.tap(find.byKey(const Key('panelSave')));
    for (var i = 0; i < 20 && sim.deviceName != 'Entrée principale'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(sim.deviceName, 'Entrée principale');
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(sim.close);
  });

  testWidgets('changement de mot de passe signalé aux projets', (tester) async {
    HttpOverrides.global = null;
    final sim = (await tester.runAsync(FakeCamera.start))!;
    final registry = _Registry();
    final cam = DiscoveredCamera(
      ip: '127.0.0.1',
      httpPort: sim.port,
      vendor: Vendor.hikvision,
      protocols: {ManagementProtocol.isapi},
    );
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    await tester.pumpWidget(
      MaterialApp(
        home: CameraDetailPage(camera: cam, registry: registry, username: 'admin', password: 'Initial123'),
      ),
    );
    await tester.tap(find.byKey(const Key('connect')));
    final field = find.widgetWithText(TextField, 'Nouveau mot de passe');
    for (var i = 0; i < 40 && field.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.enterText(field, 'Nouveau456');
    await tester.enterText(find.widgetWithText(TextField, 'Confirmer'), 'Nouveau456');
    final card = find.ancestor(of: field, matching: find.byType(Card));
    await tester.tap(find.descendant(of: card, matching: find.text('Appliquer')));
    for (var i = 0; i < 40 && registry.changed == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(registry.changed, ('admin', 'Nouveau456'));
    await tester.tap(find.byKey(const Key('saveToProject')));
    expect(registry.saved, ('admin', 'Nouveau456'));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(sim.close);
  });
}

class _Registry implements CameraRegistry {
  (String, String)? changed;
  (String, String)? saved;

  @override
  Future<void> passwordChanged(BuildContext context, DiscoveredCamera camera, String username, String password) async =>
      changed = (username, password);

  @override
  Future<void> save(
    BuildContext context,
    List<DiscoveredCamera> cameras, {
    String username = '',
    String password = '',
    ManagementProtocol? protocol,
  }) async => saved = (username, password);
}
