import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';

import 'projects_controller.dart';
import 'projects_page.dart';

class ProjectsModule extends DashModule {
  ProjectsModule({ProjectsController? controller}) : controller = controller ?? ProjectsController();

  /// Conservé entre les changements d'onglet, partagé avec le module Caméras.
  final ProjectsController controller;

  @override
  String get id => 'projects';
  @override
  String get title => 'Projets';
  @override
  String get description => 'Appareils, réglages et mots de passe rangés par site.';
  @override
  IconData get icon => Icons.folder_outlined;

  @override
  Color get accent => const Color(0xFFF97316);

  @override
  String get shortDescription => 'Appareils et mots de passe par site.';

  @override
  String get actionLabel => 'Ouvrir les projets';

  @override
  ImageProvider get illustration => const AssetImage('assets/illustration.png', package: 'module_projects');

  @override
  Widget buildPage(BuildContext context) => ProjectsPage(controller: controller);
}
