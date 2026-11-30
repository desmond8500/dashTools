import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_network/module_network.dart';
import 'package:net_config/net_config.dart';

/// Faux système : deux cartes en mémoire, les modifications sont appliquées directement.
class FakeBackend extends NetBackend {
  FakeBackend({this.elevated = false});
  bool elevated;
  final applied = <(String, IpSettings)>[];
  bool refuse = false;

  final Map<String, NetAdapter> _adapters = {
    '12': const NetAdapter(
      id: '12',
      name: 'Ethernet',
      description: 'Intel(R) Ethernet I219-LM',
      kind: AdapterKind.ethernet,
      connected: true,
      dhcp: true,
      addresses: [IpAddress('192.168.1.23', 24)],
      gateway: '192.168.1.1',
      dns: ['192.168.1.1'],
    ),
    '7': const NetAdapter(id: '7', name: 'Wi-Fi', kind: AdapterKind.wifi, dhcp: true),
  };

  @override
  String get toolName => 'faux';
  @override
  String get elevationHint => 'Demande UAC à chaque modification.';
  @override
  Future<bool> isElevated() async => elevated;
  @override
  Future<List<NetAdapter>> listAdapters() async => _adapters.values.toList();

  @override
  Future<String> apply(NetAdapter adapter, IpSettings settings) async {
    if (refuse) throw const NetConfigException('Modification annulée', cancelled: true);
    final s = settings.normalized();
    applied.add((adapter.id, s));
    _adapters[adapter.id] = NetAdapter(
      id: adapter.id,
      name: adapter.name,
      kind: adapter.kind,
      connected: adapter.connected,
      dhcp: s.dhcp,
      dnsAuto: s.effectiveDnsAuto,
      addresses: s.dhcp ? adapter.addresses : [IpAddress(s.ip!, s.prefix!)],
      gateway: s.gateway,
      dns: s.dns,
    );
    return 'ok';
  }
}

class MemoryStore extends ProfileStore {
  MemoryStore() : super(File('/inexistant/profiles.json'));
  List<NetProfile> saved = const [];
  @override
  Future<List<NetProfile>> load() async => saved;
  @override
  Future<void> save(List<NetProfile> profiles) async => saved = profiles;
}

Future<void> settle(WidgetTester tester) async {
  // Laisse passer le délai de relecture après application.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpAndSettle();
}

void main() {
  late FakeBackend backend;
  late MemoryStore store;
  late NetworkController controller;

  setUp(() {
    backend = FakeBackend();
    store = MemoryStore();
    controller = NetworkController(backend: backend, store: store);
  });

  Future<void> open(WidgetTester tester, {Size size = const Size(1400, 1000)}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: NetworkPage(controller: controller)));
    await tester.pumpAndSettle();
  }

  testWidgets('liste des cartes et bandeau administrateur', (tester) async {
    await open(tester);
    expect(find.text('Ethernet'), findsOneWidget);
    expect(find.text('Wi-Fi'), findsOneWidget);
    expect(find.textContaining('192.168.1.23/24'), findsOneWidget);
    expect(find.text('Demande UAC à chaque modification.'), findsOneWidget);
  });

  testWidgets('passer une carte en IP statique', (tester) async {
    await open(tester);
    await tester.tap(find.text('Ethernet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IP statique'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ip')), '10.0.0.50');
    await tester.enterText(find.byKey(const Key('mask')), '/8');
    await tester.enterText(find.byKey(const Key('gateway')), '10.0.0.1');
    await tester.enterText(find.byKey(const Key('dns1')), '10.0.0.1');
    await tester.enterText(find.byKey(const Key('dns2')), '');
    await tester.tap(find.byKey(const Key('apply')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nouveau : Statique 10.0.0.50/8'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmApply')));
    await settle(tester);
    expect(backend.applied.single, (
      '12',
      const IpSettings(
        dhcp: false,
        ip: '10.0.0.50',
        mask: '255.0.0.0',
        gateway: '10.0.0.1',
        dnsAuto: false,
        dns: ['10.0.0.1'],
      ),
    ));
    expect(controller.adapterNamed('Ethernet')!.dhcp, isFalse);
  });

  testWidgets('saisie invalide bloquée', (tester) async {
    await open(tester);
    await tester.tap(find.text('Ethernet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IP statique'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ip')), '10.0.0.300');
    await tester.tap(find.byKey(const Key('apply')));
    await tester.pumpAndSettle();
    expect(find.text('Configuration invalide'), findsOneWidget);
    expect(backend.applied, isEmpty);
  });

  testWidgets('créer un profil puis l\'appliquer sur sa carte préférée', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('newProfile')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profileName')), 'Labo caméras');
    await tester.tap(find.text('Choisir à chaque application'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ethernet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('IP statique'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ip')), '192.168.1.200');
    await tester.enterText(find.byKey(const Key('mask')), '255.255.255.0');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();

    expect(store.saved.single.name, 'Labo caméras');
    expect(store.saved.single.adapterName, 'Ethernet');
    expect(find.text('Labo caméras'), findsOneWidget);

    await tester.tap(find.byKey(Key('applyProfile-${store.saved.single.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmApply')));
    await settle(tester);
    expect(backend.applied.single.$1, '12');
    expect(backend.applied.single.$2.ip, '192.168.1.200');
  });

  testWidgets('UAC refusée : rien n\'est modifié', (tester) async {
    backend.refuse = true;
    await open(tester);
    // Ethernet est déjà en DHCP : pas de bouton « Passer en DHCP ».
    expect(find.byKey(const Key('dhcp-12')), findsNothing);
    await tester.tap(find.text('Ethernet'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmApply')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Modification annulée'), findsOneWidget);
    expect(backend.applied, isEmpty);
  });

  testWidgets('écran étroit : onglets cartes / profils', (tester) async {
    await open(tester, size: const Size(420, 900));
    expect(find.text('Cartes réseau'), findsOneWidget);
    await tester.tap(find.text('Profils (0)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('newProfile')), findsOneWidget);
  });
}
