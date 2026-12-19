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
  });

  testWidgets('plage invalide affiche une erreur', (tester) async {
    final c = DiscoveryController()..useSadp = false..useOnvif = false;
    c.rangesText = '10.0.0.999';
    await tester.pumpWidget(MaterialApp(home: DiscoveryPage(controller: c)));
    await tester.enterText(find.byKey(const Key('ranges')), '10.0.0.999');
    await tester.tap(find.byKey(const Key('search')));
    await tester.pump();
    expect(find.textContaining('invalide'), findsOneWidget);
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
}
