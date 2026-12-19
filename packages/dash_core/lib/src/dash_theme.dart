import 'package:material_ui/material_ui.dart';

/// Thème commun aux apps Dash (Material 3, palette « DashTools »).
///
/// Vert de l'icône en couleur principale, blanc pour le contraste, ambre en
/// accent ponctuel ; coins arrondis, cartes à bordure fine plutôt qu'à ombre.
/// Détails : docs/charte-graphique.md.
class DashTheme {
  /// Vert DashTools (fond de l'icône).
  static const green = Color(0xFF038432);

  /// Vert foncé (ombre de l'icône), survols et dégradés.
  static const greenDark = Color(0xFF026D28);

  /// Vert clair pour le thème sombre et les accents sur fond foncé.
  static const greenLight = Color(0xFF4ADE80);

  /// Fond de la barre latérale.
  static const sidebar = Color(0xFF0B1F14);

  /// Accent ponctuel (pastilles, points d'attention).
  static const amber = Color(0xFFF59E0B);

  static const seed = green;

  static const radius = 16.0;

  static ThemeData light() => _build(
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light).copyWith(
      primary: green,
      onPrimary: Colors.white,
      secondary: greenDark,
      tertiary: amber,
      surface: const Color(0xFFF6F9F7),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFEDF3EF),
      outlineVariant: const Color(0xFFE1E8E3),
    ),
  );

  static ThemeData dark() => _build(
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).copyWith(
      primary: greenLight,
      onPrimary: const Color(0xFF00391A),
      secondary: greenLight,
      tertiary: amber,
      surface: const Color(0xFF0C130F),
      surfaceContainerLowest: const Color(0xFF101A14),
      surfaceContainerLow: const Color(0xFF13201A),
      surfaceContainer: const Color(0xFF182821),
      outlineVariant: const Color(0xFF223529),
    ),
  );

  static ThemeData _build(ColorScheme s) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final buttonShape = WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)));
    const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 14));
    final base = ThemeData(colorScheme: s, useMaterial3: true, visualDensity: VisualDensity.adaptivePlatformDensity);
    final text = base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
    );
    return base.copyWith(
      scaffoldBackgroundColor: s.surface,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontSize: 20, color: s.onSurface),
        shape: Border(bottom: BorderSide(color: s.outlineVariant)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: s.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: shape.copyWith(side: BorderSide(color: s.outlineVariant)),
      ),
      dividerTheme: DividerThemeData(color: s.outlineVariant, space: 1),
      listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: s.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: s.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: s.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: s.primary, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(shape: buttonShape, padding: buttonPadding),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(shape: buttonShape, padding: buttonPadding),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(shape: buttonShape, padding: buttonPadding),
      ),
      textButtonTheme: TextButtonThemeData(style: ButtonStyle(shape: buttonShape)),
      chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
      dialogTheme: DialogThemeData(shape: shape, backgroundColor: s.surfaceContainerLowest),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: s.surfaceContainerLowest,
        indicatorColor: s.primary.withValues(alpha: 0.14),
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
