import 'package:dash_core/dash_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('nombre de colonnes selon la largeur', () {
    expect(DashBreakpoints.columnsFor(390), 1);
    expect(DashBreakpoints.columnsFor(800), 2);
    expect(DashBreakpoints.columnsFor(1200), 3);
    expect(DashBreakpoints.columnsFor(3000), 4);
  });

  Future<int> distinctColumns(WidgetTester tester, double width) async {
    await tester.binding.setSurfaceSize(Size(width, 1200));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ResponsiveGrid(children: [for (var i = 0; i < 6; i++) SizedBox(height: 50, child: Text('c$i'))]),
        ),
      ),
    ));
    return {for (var i = 0; i < 6; i++) tester.getTopLeft(find.text('c$i')).dx}.length;
  }

  testWidgets('les cartes se répartissent en colonnes', (tester) async {
    expect(await distinctColumns(tester, 400), 1);
    expect(await distinctColumns(tester, 800), 2);
    expect(await distinctColumns(tester, 1300), 3);
    await tester.binding.setSurfaceSize(null);
  });
}
