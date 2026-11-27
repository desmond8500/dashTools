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
  Widget buildPage(BuildContext context) => const Center(child: Text('Page démo'));
}

void main() {
  testWidgets('accueil liste les modules et ouvre la page', (tester) async {
    await tester.pumpWidget(MaterialApp(home: DashShell(title: 'DashTools', modules: [_Demo()])));
    expect(find.text('Module de test'), findsOneWidget);
    await tester.tap(find.text('Module de test'));
    await tester.pumpAndSettle();
    expect(find.text('Page démo'), findsOneWidget);
  });
}
