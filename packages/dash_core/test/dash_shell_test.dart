import 'dart:io';

import 'package:dash_core/dash_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Demo extends DashModule {
  @override
  String get id => 'demo';
  @override
  String get title => 'Démo';
  @override
  String get description => 'Module de test';
  @override
  IconData get icon => Icons.build;
  @override
  Widget buildPage(BuildContext context) => const _DemoPage();
}

class _DemoPage extends StatefulWidget {
  const _DemoPage();
  @override
  State<_DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<_DemoPage> {
  int count = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Text('Page démo'),
      TextButton(onPressed: () => setState(() => count++), child: Text('compte $count')),
      for (final v in [true, false])
        TextButton(onPressed: () => DashFullscreenNotification(v).dispatch(context), child: Text('plein $v')),
    ],
  );
}

/// Taille de la fenêtre, vue aussi par MediaQuery (contrairement à setSurfaceSize).
Future<void> _window(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(null);
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('accueil liste les modules et ouvre la page', (tester) async {
    await tester.pumpWidget(MaterialApp(home: DashShell(title: 'DashTools', modules: [_Demo()])));
    expect(find.text('Module de test'), findsOneWidget);
    await tester.tap(find.text('Module de test'));
    await tester.pumpAndSettle();
    expect(find.text('Page démo'), findsOneWidget);
  });

  testWidgets('barre latérale réduite, mémorisée ; plein écran sans perdre la page', (tester) async {
    await _window(tester, const Size(1300, 800));
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/DashTools/ui.json');
    final shell = MaterialApp(
      home: DashShell(title: 'DashTools', modules: [_Demo()], prefs: DashPrefs(file)),
    );
    await tester.pumpWidget(shell);
    await tester.tap(find.text('Démo').first);
    await tester.pump();
    await tester.tap(find.text('compte 0'));
    await tester.pump();

    await tester.tap(find.byKey(const Key('sidebarToggle')));
    await tester.pump();
    expect(find.text('Réduire le menu'), findsNothing);
    expect(find.text('DashTools'), findsNothing);
    expect(find.text('compte 1'), findsOneWidget);
    expect(DashPrefs(file).flag('sidebarCompact'), isTrue);

    await tester.tap(find.text('plein true'));
    await tester.pump();
    expect(find.byKey(const Key('sidebarToggle')), findsNothing);
    expect(find.text('compte 1'), findsOneWidget);
    await tester.tap(find.text('plein false'));
    await tester.pump();
    expect(find.byKey(const Key('sidebarToggle')), findsOneWidget);

    // Trop étroit pour la barre complète : pas de bouton.
    await _window(tester, const Size(900, 800));
    await tester.pump();
    expect(find.byKey(const Key('sidebarToggle')), findsNothing);
  });

  test('préférences illisibles ignorées', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/ui.json')..writeAsStringSync('{cassé');
    expect(DashPrefs(file).flag('x'), isFalse);
  });
}
