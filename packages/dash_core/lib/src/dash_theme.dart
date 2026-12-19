import 'package:material_ui/material_ui.dart';

/// Thème commun aux apps Dash (Material 3, palette « DashTools »).
///
/// Bleu franc en couleur principale, cyan et ambre en accents (les couleurs
/// de l'icône), coins arrondis, cartes à bordure fine plutôt qu'à ombre.
class DashTheme {
  static const seed = Color(0xFF2563EB);
  static const navy = Color(0xFF0F1B3D);
  static const cyan = Color(0xFF06B6D4);
  static const amber = Color(0xFFF59E0B);

  /// Fond de l'en-tête de l'accueil (bleu de l'icône).
  static const brandBlue = Color(0xFF1D4ED8);

  static const radius = 16.0;

  static ThemeData light() => _build(
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light).copyWith(
      primary: seed,
      secondary: cyan,
      tertiary: amber,
      surface: const Color(0xFFF6F8FC),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFEEF2F9),
      outlineVariant: const Color(0xFFE2E8F0),
    ),
  );

  static ThemeData dark() => _build(
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).copyWith(
      primary: const Color(0xFF60A5FA),
      secondary: cyan,
      tertiary: amber,
      surface: const Color(0xFF0B1220),
      surfaceContainerLowest: const Color(0xFF0E1627),
      surfaceContainerLow: const Color(0xFF111B2E),
      surfaceContainer: const Color(0xFF16213A),
      outlineVariant: const Color(0xFF1F2B45),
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
