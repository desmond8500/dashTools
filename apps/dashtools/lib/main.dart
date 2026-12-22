import 'package:dash_core/dash_core.dart';
import 'package:dash_update/dash_update.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:module_network/module_network.dart';
import 'package:module_projects/module_projects.dart';

void main() => runApp(DashToolsApp(prefs: DashPrefs.standard()));

class DashToolsApp extends StatelessWidget {
  DashToolsApp({super.key, UpdateController? updates, this.checkUpdatesOnStart = true, DashPrefs? prefs})
    : updates = updates ?? UpdateController(),
      prefs = prefs ?? DashPrefs();

  /// Mises à jour depuis les GitHub Releases (bannière au démarrage + page dédiée).
  final UpdateController updates;
  final bool checkUpdatesOnStart;

  /// Panneaux et menu réduits.
  final DashPrefs prefs;

  /// Appareils enregistrés, partagés entre les modules Projets et Caméras.
  late final projects = ProjectsController();

  /// Ajouter ici les prochains modules.
  /// Version affichée dans la barre latérale.
  late final Future<String> version = updates.loadCurrent().then((v) => 'v$v');

  late final List<DashModule> modules = [
    CamerasModule(registry: ProjectCameraRegistry(projects), imouCloud: ProjectImouCloudStore(projects), prefs: prefs),
    ProjectsModule(controller: projects),
    NetworkModule(),
    UpdatesModule(updates),
  ];

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'DashTools',
    debugShowCheckedModeBanner: false,
    theme: DashTheme.light(),
    darkTheme: DashTheme.dark(),
    home: UpdateBanner(
      controller: updates,
      checkOnStart: checkUpdatesOnStart,
      child: DashShell(
        title: 'DashTools',
        modules: modules,
        version: version,
        prefs: prefs,
        homeHeader: (context, open) => NetworkStatusBanner(onConfigure: () => open?.call('network')),
      ),
    ),
  );
}
