import 'package:material_ui/material_ui.dart';

/// Points de rupture communs aux apps Dash.
class DashBreakpoints {
  /// Largeur minimale d'une colonne de cartes.
  static const minColumnWidth = 360.0;
  static const maxColumns = 4;

  /// Nombre de colonnes pour une largeur disponible donnée.
  static int columnsFor(double width, {double minColumnWidth = minColumnWidth, int maxColumns = maxColumns}) =>
      (width / minColumnWidth).floor().clamp(1, maxColumns);
}

/// Grille de cartes qui passe de 1 à N colonnes selon la largeur disponible.
///
/// Disposition « maçonnerie » : chaque carte va dans la colonne la moins
/// remplie (estimation par [weights]), sans imposer une hauteur commune,
/// ce qui évite les trous quand les cartes ont des tailles différentes.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.weights,
    this.spacing = 12,
    this.minColumnWidth = DashBreakpoints.minColumnWidth,
    this.maxColumns = DashBreakpoints.maxColumns,
  });

  final List<Widget> children;

  /// Hauteur relative estimée de chaque enfant (1 par défaut).
  final List<double>? weights;
  final double spacing;
  final double minColumnWidth;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = DashBreakpoints.columnsFor(
          constraints.maxWidth,
          minColumnWidth: minColumnWidth,
          maxColumns: maxColumns,
        );
        if (cols == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: spacing), c],
            ],
          );
        }
        final columns = List.generate(cols, (_) => <Widget>[]);
        final load = List.filled(cols, 0.0);
        for (final (i, child) in children.indexed) {
          var target = 0;
          for (var c = 1; c < cols; c++) {
            if (load[c] < load[target]) target = c;
          }
          if (columns[target].isNotEmpty) columns[target].add(SizedBox(height: spacing));
          columns[target].add(child);
          load[target] += weights != null && i < weights!.length ? weights![i] : 1;
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, col) in columns.indexed) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: col),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Limite la largeur du contenu sur très grand écran et le centre.
class DashContentWidth extends StatelessWidget {
  const DashContentWidth({super.key, required this.child, this.maxWidth = 1600});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}
