import 'package:dashtools/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('l\'accueil affiche les modules Caméras, Réseau et Mises à jour', (tester) async {
    await tester.pumpWidget(DashToolsApp(checkUpdatesOnStart: false));
    expect(find.text('Caméras'), findsWidgets);
    expect(find.text('Réseau'), findsWidgets);
    expect(find.text('Mises à jour'), findsWidgets);
  });
}
