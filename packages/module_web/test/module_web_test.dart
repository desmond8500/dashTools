import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_web/module_web.dart';
import 'package:web_ie/web_ie.dart';

/// Retient les ouvertures au lieu de lancer le programme.
class FakeBrowser extends IeBrowser {
  FakeBrowser() : super(source: File('absent'), cacheDir: Directory('absent'));
  final opened = <(String, IeMode)>[];
  bool fail = false;

  @override
  Future<void> open(Uri url, {IeMode mode = IeMode.ie7}) async {
    if (fail) throw const IeBrowserException('pas de moteur');
    opened.add(('$url', mode));
  }
}

void main() {
  late FakeBrowser browser;
  late WebOpener opener;

  Future<void> pump(WidgetTester tester, {WebDeviceSource? devices}) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    browser = FakeBrowser();
    opener = WebOpener(browser: browser, history: WebHistory());
    await tester.pumpWidget(MaterialApp(home: WebPage(opener: opener, devices: devices)));
  }

  testWidgets('ouvre une adresse en IE7 et la retient', (tester) async {
    await pump(tester);
    await tester.enterText(find.byKey(const Key('webAddress')), '10.0.0.5:81');
    await tester.tap(find.byKey(const Key('webOpen')));
    await tester.pumpAndSettle();
    expect(browser.opened, [('http://10.0.0.5:81/', IeMode.ie7)]);
    expect(find.text('http://10.0.0.5:81/'), findsOneWidget);

    await tester.tap(find.byTooltip('Retirer'));
    await tester.pumpAndSettle();
    expect(opener.history.entries, isEmpty);
  });

  testWidgets('la version choisie sert et se retrouve depuis les récentes', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('webMode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Internet Explorer 9').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('webAddress')), '10.0.0.5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('http://10.0.0.5/'));
    await tester.pumpAndSettle();
    expect(browser.opened, [('http://10.0.0.5/', IeMode.ie9), ('http://10.0.0.5/', IeMode.ie9)]);
  });

  testWidgets('adresse invalide et échec de lancement', (tester) async {
    await pump(tester);
    await tester.enterText(find.byKey(const Key('webAddress')), 'ftp://x');
    await tester.tap(find.byKey(const Key('webOpen')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Adresse invalide'), findsOneWidget);
    expect(browser.opened, isEmpty);

    browser.fail = true;
    await tester.enterText(find.byKey(const Key('webAddress')), '10.0.0.5');
    await tester.tap(find.byKey(const Key('webOpen')));
    await tester.pumpAndSettle();
    expect(find.text('pas de moteur'), findsOneWidget);
    expect(opener.history.entries, isEmpty);
  });

  testWidgets('appareils des projets', (tester) async {
    await pump(
      tester,
      devices: WebDeviceSource(
        load: () async {},
        changes: ChangeNotifier(),
        read: () => [(name: 'Portail', detail: 'Contrôle d\'accès', url: Uri.parse('http://10.0.0.9/'))],
      ),
    );
    await tester.tap(find.text('Portail'));
    await tester.pumpAndSettle();
    expect(browser.opened, [('http://10.0.0.9/', IeMode.ie7)]);
    expect(opener.history.entries.single.name, 'Portail');
  });
}
