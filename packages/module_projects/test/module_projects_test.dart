import 'dart:io';

import 'package:cam_net/cam_net.dart';
import 'package:cam_net/simulator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:module_projects/module_projects.dart';
import 'package:project_store/project_store.dart';
import 'package:web_ie/web_ie.dart';

void main() {
  late Directory dir;
  late File file;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('module_projects');
    file = File('${dir.path}/projects.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  late _FakeBrowser browser;
  ProjectsController controller() => ProjectsController(
    openFile: () async => ProjectFile(file),
    web: WebOpener(browser: browser = _FakeBrowser(), history: WebHistory()),
  );

  /// Laisse passer le chiffrement et les écritures (vrais fichiers, vrai isolat).
  Future<void> until(WidgetTester t, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
    await t.pump(const Duration(milliseconds: 400));
  }

  bool seen(Finder f) => f.evaluate().isNotEmpty;

  Future<ProjectsController> open(WidgetTester t, Size size) async {
    final c = controller();
    await t.binding.setSurfaceSize(size);
    await t.pumpWidget(MaterialApp(home: ProjectsPage(controller: c)));
    await until(t, () => c.loaded);
    return c;
  }

  testWidgets('cloud Imou : compte vérifié, chiffré, puis photo d\'une caméra en veille', (t) async {
    HttpOverrides.global = null;
    final cloud = (await t.runAsync(FakeImouCloud.start))!;
    final c = controller();
    ImouCloudPage page() => ImouCloudPage(
      key: UniqueKey(),
      store: ProjectImouCloudStore(c),
      deviceId: 'BAT0001',
      clientFactory: (a) => ImouCloudClient(a, baseUri: cloud.uri, pause: (_) async {}),
    );
    await t.binding.setSurfaceSize(const Size(420, 1200));
    await t.pumpWidget(MaterialApp(home: page()));
    await until(t, () => seen(find.byKey(const Key('imouSave'))));
    await t.enterText(find.byKey(const Key('imouAppId')), FakeImouCloud.appId);
    await t.enterText(find.byKey(const Key('imouAppSecret')), 'faux');
    await t.tap(find.byKey(const Key('imouSave')));
    await until(t, () => seen(find.textContaining('App Secret refusé')));
    expect(file.existsSync(), isFalse);

    await t.enterText(find.byKey(const Key('imouAppSecret')), FakeImouCloud.appSecret);
    await t.tap(find.byKey(const Key('imouSave')));
    await until(t, () => seen(find.byKey(const Key('masterNew'))));
    for (final k in ['masterNew', 'masterConfirm']) {
      await t.enterText(find.descendant(of: find.byKey(Key(k)), matching: find.byType(TextField)), 'maître-123');
    }
    await t.tap(find.byKey(const Key('masterSubmit')));
    await until(t, () => seen(find.textContaining('photo de')));
    expect(cloud.calls, contains('setDeviceCameraStatus'));
    expect(find.text('Jardin · Mobile'), findsOneWidget);
    expect(file.readAsStringSync(), isNot(contains(FakeImouCloud.appSecret)));

    // Retour sur la page, coffre verrouillé : le mot de passe maître est demandé.
    c.lock();
    await t.pumpWidget(MaterialApp(home: page()));
    await until(t, () => seen(find.byKey(const Key('master'))));
    await t.enterText(find.descendant(of: find.byKey(const Key('master')), matching: find.byType(TextField)), 'maître-123');
    await t.tap(find.byKey(const Key('masterSubmit')));
    await until(t, () => seen(find.textContaining('photo de')));

    await t.tap(find.byKey(const Key('imouMenu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Oublier ce compte'));
    await until(t, () => c.imouCloud == null && seen(find.byKey(const Key('imouSave'))));
    c.lock();
    await t.pumpWidget(const SizedBox());
    await t.runAsync(cloud.close);
  });

  testWidgets('projet, sous-projet, appareil avec mot de passe chiffré, affichage après verrouillage', (t) async {
    final c = await open(t, const Size(1400, 900));
    await t.tap(find.byKey(const Key('addProject')));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(of: find.byKey(const Key('projectName')), matching: find.byType(TextField)),
      'Hôtel',
    );
    await t.tap(find.byKey(const Key('projectSave')));
    await until(t, () => c.selected?.name == 'Hôtel');

    await t.tap(find.byKey(const Key('addSubproject')));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(of: find.byKey(const Key('projectName')), matching: find.byType(TextField)),
      'Étage 1',
    );
    await t.tap(find.byKey(const Key('projectSave')));
    await until(t, () => c.selected?.name == 'Étage 1');
    expect(c.path(c.selectedId!), 'Hôtel › Étage 1');

    await t.tap(find.byKey(const Key('addDevice')));
    await t.pumpAndSettle();
    Future<void> fill(String key, String text) =>
        t.enterText(find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)), text);
    await fill('deviceName', 'Caméra hall');
    await fill('deviceIp', '192.168.1.300');
    await t.tap(find.byKey(const Key('deviceSave')));
    await t.pump();
    expect(find.textContaining('pas valide'), findsOneWidget);
    await fill('deviceIp', '192.168.1.30');
    await fill('deviceUser', 'admin');
    await fill('devicePassword', 'Secret&99');
    await t.tap(find.byKey(const Key('deviceSave')));
    await t.pumpAndSettle();
    await fill('masterNew', 'maître-123');
    await fill('masterConfirm', 'maître-124');
    await t.tap(find.byKey(const Key('masterSubmit')));
    await t.pump();
    expect(find.text('Les deux saisies sont différentes'), findsOneWidget);
    await fill('masterConfirm', 'maître-123');
    await t.tap(find.byKey(const Key('masterSubmit')));
    await until(t, () => c.devices.isNotEmpty && seen(find.byKey(const Key('hiddenPassword'))));
    expect(file.readAsStringSync(), isNot(contains('Secret&99')));
    await t.tap(find.byKey(const Key('deviceWeb')));
    expect(browser.opened, ['http://192.168.1.30/']);

    c.lock();
    await t.pump();
    await t.tap(find.byKey(const Key('reveal')));
    await t.pumpAndSettle();
    await fill('master', 'mauvais-mdp');
    await t.tap(find.byKey(const Key('masterSubmit')));
    await until(t, () => seen(find.text('Mot de passe maître incorrect')));
    await fill('master', 'maître-123');
    await t.tap(find.byKey(const Key('masterSubmit')));
    await until(t, () => seen(find.text('Secret&99')));
    c.lock();
    await t.pump();
    expect(find.text('Secret&99'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('caméra trouvée : enregistrée, puis mise à jour sans doublon', (t) async {
    final c = await open(t, const Size(1000, 900));
    await t.runAsync(() => c.saveProject(const Project(id: 'p', name: 'Site')));
    c.select('p');
    final registry = ProjectCameraRegistry(c);
    final cam = DiscoveredCamera(ip: '10.0.0.5', vendor: Vendor.dahua, model: 'IPC-HFW2431S', mac: 'aa:bb:cc:00:11:22');
    await t.pump();
    final context = t.element(find.byType(ProjectsPage));
    registry.save(context, [cam]);
    await until(t, () => seen(find.byKey(const Key('cameraSave'))));
    await t.tap(find.byKey(const Key('cameraSave')));
    await until(t, () => c.devices.length == 1);
    expect(c.devices.single.brand, 'Dahua');
    expect(c.devices.single.password, isNull);
    expect(c.hasVault, isFalse, reason: 'pas de mot de passe maître sans mot de passe à enregistrer');
    await until(t, () => !seen(find.byKey(const Key('cameraSave'))));

    expect(registry.savedName(cam), c.devices.single.name);
    // Même adresse sur un autre site, sans MAC ni numéro de série : pas de nom.
    expect(registry.savedName(DiscoveredCamera(ip: '10.0.0.5')), isNull);

    cam.ip = '10.0.0.9';
    registry.save(context, [cam]);
    await until(t, () => seen(find.text('Mettre à jour')));
    await t.tap(find.byKey(const Key('cameraSave')));
    await until(t, () => c.devices.single.ip == '10.0.0.9');
    await until(t, () => !seen(find.byKey(const Key('cameraSave'))));
  });

  testWidgets('fenêtre étroite : arborescence, projet, fiche, retour', (t) async {
    file.writeAsStringSync(
      '{"version":1,"projects":[{"id":"a","name":"Hôtel du Lac"},{"id":"b","name":"Bâtiment A","parentId":"a"}],'
      '"devices":[{"id":"d","projectId":"b","name":"Caméra hall","kind":"camera","ip":"10.0.0.1"}]}',
    );
    final c = await open(t, const Size(360, 740));
    await t.tap(find.text('Bâtiment A'));
    await t.pumpAndSettle();
    await t.tap(find.text('Caméra hall'));
    await t.pumpAndSettle();
    expect(find.text('Configurer'), findsOneWidget);
    await t.tap(find.byKey(const Key('deviceEdit')));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).last, const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('addExtra')), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('projectBack')));
    await t.pumpAndSettle();
    expect(c.selectedId, 'a');
    await t.tap(find.byKey(const Key('projectBack')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('projectSearch')), 'hall');
    await t.pumpAndSettle();
    expect(find.text('Caméra hall'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('suppression en cascade, déplacement, réinitialisation du coffre', () async {
    final c = controller();
    await c.saveProject(const Project(id: 'a', name: 'A'));
    await c.saveProject(const Project(id: 'b', name: 'B', parentId: 'a'));
    await c.saveProject(const Project(id: 'z', name: 'Z'));
    await c.createVault('maître-123');
    await c.saveDevices([
      SavedDevice(id: '1', projectId: 'b', name: 'un', password: await c.encrypt('x', '1')),
      const SavedDevice(id: '2', projectId: 'z', name: 'deux'),
    ]);
    expect(c.countIn('a'), 1);
    expect(c.subtree('a'), {'a', 'b'});
    await c.changeMaster('maître-123', 'maître-456');
    expect(await c.decrypt(c.device('1')!), 'x');
    await c.resetVault();
    expect(c.device('1')!.password, isNull);
    expect(c.hasVault, isFalse);
    await c.deleteProject('a');
    expect(c.projects.map((p) => p.id), ['z']);
    expect(c.devices.map((d) => d.id), ['2']);
    final again = controller();
    await again.load();
    expect(again.devices.single.name, 'deux');
    c.dispose();
  });

  test('fichier illisible : rien n\'est écrasé', () async {
    file.writeAsStringSync('{abîmé');
    final c = controller();
    await c.load();
    expect(c.error, isNotNull);
    await expectLater(c.saveProject(const Project(id: 'a', name: 'A')), throwsStateError);
    expect(file.readAsStringSync(), '{abîmé');
  });

  test('aller-retour caméra → appareil → caméra', () {
    final cam = DiscoveredCamera(
      ip: '10.0.0.5',
      vendor: Vendor.imou,
      model: 'IPC-C22E',
      onvifXAddrs: ['http://10.0.0.5:8000/onvif/device_service'],
    );
    final d = deviceFromCamera(cam, projectId: 'p', name: 'x', protocol: ManagementProtocol.onvif);
    final moved = SavedDevice.fromJson({...d.toJson(), 'ip': '10.0.0.6'});
    final back = cameraFromDevice(moved);
    expect(back.vendor, Vendor.imou);
    expect(back.onvifXAddrs, ['http://10.0.0.6:8000/onvif/device_service']);
  });
}

/// Navigateur IE qui retient les adresses au lieu de les ouvrir.
class _FakeBrowser extends IeBrowser {
  _FakeBrowser() : super(source: File('absent'), cacheDir: Directory('absent'));
  final opened = <String>[];

  @override
  Future<void> open(Uri url, {IeMode mode = IeMode.ie7}) async => opened.add('$url');
}
