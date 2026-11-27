import 'package:dashtools/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('l\'accueil affiche le module Caméras', (tester) async {
    await tester.pumpWidget(DashToolsApp());
    expect(find.text('Caméras'), findsWidgets);
  });
}
