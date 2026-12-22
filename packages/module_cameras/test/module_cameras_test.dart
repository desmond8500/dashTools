import 'dart:io';

import 'package:cam_net/cam_net.dart';
import 'package:cam_net/simulator.dart';
import 'package:dash_core/dash_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:web_ie/web_ie.dart';

/// Taille de la fenêtre, vue aussi par MediaQuery (contrairement à setSurfaceSize).
Future<void> _window(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(null);
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
}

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

  testWidgets('panneau : Imou injoignable, explication pour les modèles sur batterie', (tester) async {
    HttpOverrides.global = null;
    final cam = DiscoveredCamera(ip: '127.0.0.1', httpPort: 1, vendor: Vendor.imou);
    await tester.binding.setSurfaceSize(const Size(700, 1400));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CameraPanel(camera: cam))));
    expect(find.textContaining('sur batterie'), findsNothing);
    await tester.enterText(find.byKey(const Key('panelPassword')), 'x');
    await tester.tap(find.byKey(const Key('panelConnect')));
    for (var i = 0; i < 40 && find.textContaining('sur batterie').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.textContaining('sur batterie'), findsOneWidget);
  });

  testWidgets('interface web : ouverte dans le navigateur IE sur le port de la caméra', (tester) async {
    final browser = _FakeBrowser();
    final web = WebOpener(browser: browser, history: WebHistory());
    final cam = DiscoveredCamera(ip: '192.168.1.64', httpPort: 81, vendor: Vendor.hikvision);
    await tester.binding.setSurfaceSize(const Size(500, 1400));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CameraPanel(camera: cam, web: web)),
      ),
    );
    await tester.tap(find.text('Interface web (IE)'));
    await tester.pumpWidget(MaterialApp(home: CameraDetailPage(camera: cam, web: web)));
    await tester.tap(find.text('Interface web (IE)'));
    expect(browser.opened, ['http://192.168.1.64:81/', 'http://192.168.1.64:81/']);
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

  testWidgets('liste : nom de la caméra, sinon nom du projet, sinon IP', (tester) async {
    final registry = _Registry()..names['aa'] = 'Portail (projet)';
    final c = DiscoveryController()
      ..rangesText = '10.0.0.0/24'
      ..cameras = [
        DiscoveredCamera(ip: '10.0.0.1', vendor: Vendor.dahua, model: 'SD49225XA', name: 'Quai de livraison'),
        DiscoveredCamera(ip: '10.0.0.2', vendor: Vendor.hikvision, mac: 'aa', name: 'IP CAMERA'),
        DiscoveredCamera(ip: '10.0.0.3', vendor: Vendor.hikvision),
      ];
    await tester.binding.setSurfaceSize(const Size(900, 900));
    await tester.pumpWidget(MaterialApp(home: DiscoveryPage(controller: c, registry: registry)));
    expect(find.text('Quai de livraison'), findsOneWidget);
    expect(find.textContaining('10.0.0.1 · Dahua · SD49225XA'), findsOneWidget);
    expect(find.text('Portail (projet)'), findsOneWidget);
    expect(find.text('10.0.0.3'), findsOneWidget);
    registry.names['aa'] = 'Entrée';
    registry.changes.value++;
    await tester.pump();
    expect(find.text('Entrée'), findsOneWidget);
  });

  testWidgets('PTZ : maintien, relâchement, onglet quitté et position', (tester) async {
    HttpOverrides.global = null;
    final sim = (await tester.runAsync(FakeCamera.start))!;
    final cam = DiscoveredCamera(ip: '127.0.0.1', httpPort: sim.port, protocols: {ManagementProtocol.isapi});
    Future<void> until(bool Function() ok) async {
      for (var i = 0; i < 60 && !ok(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      expect(ok(), isTrue);
    }

    var changed = 0;
    await tester.binding.setSurfaceSize(const Size(360, 1400)); // le plus étroit
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CameraPanel(camera: cam, onChanged: () => changed++),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('panelPassword')), 'Initial123');
    await tester.tap(find.byKey(const Key('panelConnect')));
    await until(() => find.byKey(const Key('panelTab2')).evaluate().isNotEmpty);
    expect(changed, 1);
    await tester.tap(find.byKey(const Key('panelTab2')));
    await tester.pump();

    final moves = sim.ptz!.moves;
    final press = await tester.startGesture(tester.getCenter(find.byKey(const Key('ptz:-1,1,0'))));
    await until(() => moves.isNotEmpty);
    expect(moves.single, const PtzMove(pan: -0.5, tilt: 0.5));
    await press.moveBy(const Offset(0, 200)); // le doigt glisse hors du bouton
    await press.up();
    await until(() => moves.last.isStop);

    await until(() => find.text('Choisir une position').evaluate().isNotEmpty);
    await tester.tap(find.byType(DropdownButtonFormField<PtzPreset>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parking').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ptzGoto')));
    await until(() => sim.ptz!.lastGoto == '2');

    // Onglet quitté bouton enfoncé : la caméra s'arrête.
    await tester.startGesture(tester.getCenter(find.byKey(const Key('ptz:0,0,1'))));
    await until(() => moves.last.zoom == 0.5);
    await tester.tap(find.byKey(const Key('panelTab0')), pointer: 9);
    await tester.pump();
    await until(() => moves.last.isStop);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(sim.close);
  });

  group('panneaux réduits', () {
    DiscoveryController controller() => DiscoveryController()
      ..rangesText = '10.0.0.0/24'
      ..cameras = [
        DiscoveredCamera(ip: '10.0.0.1', vendor: Vendor.dahua, name: 'Quai'),
        DiscoveredCamera(ip: '10.0.0.2', vendor: Vendor.hikvision),
      ];

    testWidgets('grand écran : colonnes étroites puis détails en plein écran', (tester) async {
      await _window(tester, const Size(1500, 900));
      final prefs = DashPrefs();
      final c = controller()..useSadp = false..useOnvif = false..useDahua = false;
      final page = CamerasModule(controller: c, prefs: prefs);
      await tester.pumpWidget(MaterialApp(home: DashShell(title: 'DashTools', modules: [page])));
      await tester.tap(find.text('Caméras').first);
      await tester.pump();

      await tester.tap(find.byKey(const Key('searchToggle')));
      await tester.pump();
      expect(find.byKey(const Key('ranges')), findsNothing);
      await tester.tap(find.byKey(const Key('resultsToggle')));
      await tester.pump();
      expect(find.text('Appareils détectés'), findsNothing);
      expect(prefs.flag('camerasSearchCompact') && prefs.flag('camerasResultsCompact'), isTrue);

      await tester.tap(find.text('.1'));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('panelPassword')), 'saisie');
      await tester.tap(find.byKey(const Key('panelFullscreen')));
      await tester.pump();
      expect(find.byKey(const Key('sidebarToggle')), findsNothing);
      expect(find.byKey(const Key('resultsToggle')), findsNothing);
      expect(find.text('saisie'), findsOneWidget); // même panneau, rien de perdu
      expect(tester.takeException(), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const Key('sidebarToggle')), findsOneWidget);
      expect(find.text('.2'), findsOneWidget);
      expect(find.text('saisie'), findsOneWidget);

      // Caméra disparue des résultats : on ne reste pas coincé en plein écran.
      await tester.tap(find.byKey(const Key('panelFullscreen')));
      await tester.pump();
      c.update((c) => c.cameras = const []);
      await tester.pump();
      expect(find.byKey(const Key('sidebarToggle')), findsOneWidget);

      // Recherche invalide depuis la colonne réduite : la carte se rouvre sur l'erreur.
      await tester.pump();
      c.rangesText = '10.0.0.999';
      await tester.tap(find.byKey(const Key('searchToggle')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('ranges')), '10.0.0.999');
      await tester.tap(find.byKey(const Key('searchToggle')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('search')));
      await tester.pump();
      expect(find.textContaining('invalide'), findsOneWidget);
    });

    testWidgets('plein écran conservé quand la fenêtre rétrécit', (tester) async {
      await _window(tester, const Size(1500, 900));
      final page = CamerasModule(controller: controller());
      await tester.pumpWidget(MaterialApp(home: DashShell(title: 'DashTools', modules: [page])));
      await tester.tap(find.text('Caméras').first);
      await tester.pump();
      await tester.tap(find.text('Quai'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('panelFullscreen')));
      await tester.pump();
      await _window(tester, const Size(500, 800));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('panelFullscreen')));
      await tester.pump();
      expect(find.byKey(const Key('ranges')), findsOneWidget); // page mobile et sa navigation
      expect(find.text('Accueil'), findsOneWidget);
    });

    testWidgets('mobile : les cartes se réduisent à leur titre', (tester) async {
      await _window(tester, const Size(400, 1600));
      await tester.pumpWidget(MaterialApp(home: DiscoveryPage(controller: controller())));
      await tester.tap(find.byKey(const Key('searchToggle')));
      await tester.pump();
      expect(find.byKey(const Key('ranges')), findsNothing);
      expect(find.byKey(const Key('search')), findsOneWidget);
      expect(find.text('Quai'), findsOneWidget);
      await tester.tap(find.byKey(const Key('resultsToggle')));
      await tester.pump();
      expect(find.text('Quai'), findsNothing);
      expect(find.text('Appareils détectés'), findsOneWidget);
    });
  });
}

class _Registry implements CameraRegistry {
  final names = <String, String>{};

  @override
  Future<void> load() async {}

  @override
  final ValueNotifier<int> changes = ValueNotifier(0);

  @override
  String? savedName(DiscoveredCamera camera) => names[camera.mac];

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

/// Navigateur IE qui retient les adresses au lieu de les ouvrir.
class _FakeBrowser extends IeBrowser {
  _FakeBrowser() : super(source: File('absent'), cacheDir: Directory('absent'));
  final opened = <String>[];

  @override
  Future<void> open(Uri url, {IeMode mode = IeMode.ie7}) async => opened.add('$url');
}
