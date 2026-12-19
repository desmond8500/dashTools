import 'package:material_ui/material_ui.dart';

/// Contrat d'une fonctionnalité DashTools.
///
/// Chaque outil (caméras, puis les suivants) est un package qui expose une
/// implémentation de [DashModule] ; l'app l'enregistre dans le [DashShell].
abstract class DashModule {
  const DashModule();

  /// Identifiant stable (utilisé plus tard pour les liens profonds Dash).
  String get id;
  String get title;
  String get description;
  IconData get icon;

  /// Couleur d'accent du module (tuile de l'accueil, menu). `null` : couleur
  /// principale du thème.
  Color? get accent => null;

  /// Illustration de la carte d'accueil (`null` : icône sur fond coloré).
  ImageProvider? get illustration => null;

  /// Libellé du bouton de la carte d'accueil (« Rechercher des caméras »...).
  String get actionLabel => 'Ouvrir';

  /// Description courte pour l'accueil mobile (par défaut [description]).
  String get shortDescription => description;

  /// Plateformes où le module est utilisable (toutes par défaut).
  bool get isAvailable => true;

  /// Écran principal du module.
  Widget buildPage(BuildContext context);
}
