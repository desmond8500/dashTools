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

  /// Fond de la barre latérale (bleu nuit).
  static const sidebar = Color(0xFF0E1830);

  /// Vert « en ligne / connecté » (pastilles d'état).
  static const online = Color(0xFF16C45F);

  /// Fond vert pâle des bandeaux d'état et de l'élément sélectionné.
  static const greenTint = Color(0xFFE3F8ED);

  /// Bordure des bandeaux d'état verts.
  static const greenTintBorder = Color(0xFFBDEBD0);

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
      surface: const Color(0xFFF1F4FB),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFE9EEF7),
      outlineVariant: const Color(0xFFE0E6EF),
    ),
  );

  static ThemeData dark() => _build(
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).copyWith(
      primary: greenLight,
      onPrimary: const Color(0xFF00391A),
      secondary: greenLight,
      tertiary: amber,
      surface: const Color(0xFF0A1122),
      surfaceContainerLowest: const Color(0xFF111A2E),
      surfaceContainerLow: const Color(0xFF142036),
      surfaceContainer: const Color(0xFF1A2742),
      outlineVariant: const Color(0xFF24314D),
    ),
  );

  static ThemeData _build(ColorScheme s) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final buttonShape = WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)));
    const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 14));
    final base = ThemeData(colorScheme: s, useMaterial3: true, visualDensity: VisualDensity.adaptivePlatformDensity);
    final text = base.textTheme.copyWith(
      displaySmall: base.textTheme.displaySmall?.copyWith(
        fontSize: 36,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
      ),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w800,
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
      // Titres de page en grand, sans barre visible (maquettes v0.5.0).
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        toolbarHeight: 76,
        titleSpacing: 24,
        titleTextStyle: text.headlineMedium?.copyWith(fontSize: 34, color: s.onSurface),
      ),
      checkboxTheme: CheckboxThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5))),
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
