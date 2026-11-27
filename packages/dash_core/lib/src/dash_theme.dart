import 'package:material_ui/material_ui.dart';

/// Thème Material 3 commun aux apps Dash.
class DashTheme {
  static const seed = Color(0xFF1565C0);

  static ThemeData light() => ThemeData(
        colorSchemeSeed: seed,
        brightness: Brightness.light,
        useMaterial3: true,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      );

  static ThemeData dark() => ThemeData(
        colorSchemeSeed: seed,
        brightness: Brightness.dark,
        useMaterial3: true,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      );
}
