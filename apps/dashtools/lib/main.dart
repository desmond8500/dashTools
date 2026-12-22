import 'package:dash_core/dash_core.dart';
import 'package:dash_update/dash_update.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:module_network/module_network.dart';
import 'package:module_projects/module_projects.dart';
import 'package:module_web/module_web.dart';
import 'package:web_ie/web_ie.dart';

/// `dashtools --web 192.168.1.64` ouvre aussi cette adresse dans le navigateur IE
/// (raccourci Windows vers un appareil).
void main(List<String> args) {
  final app = DashToolsApp(prefs: DashPrefs.standard());
  runApp(app);
  final i = args.indexOf('--web');
  final url = i >= 0 && i + 1 < args.length ? IeBrowser.parseAddress(args[i + 1]) : null;
  if (url != null) app.web?.open(url).catchError((Object e) => debugPrint('$e'));
}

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
  late final projects = ProjectsController(web: web);

  /// Navigateur IE ; `null` ailleurs que sous Windows.
  late final WebOpener? web = IeBrowser.isSupported ? WebOpener() : null;

  /// Ajouter ici les prochains modules.
  /// Version affichée dans la barre latérale.
  late final Future<String> version = updates.loadCurrent().then((v) => 'v$v');

  late final List<DashModule> modules = [
    CamerasModule(registry: ProjectCameraRegistry(projects), imouCloud: ProjectImouCloudStore(projects), web: web, prefs: prefs),
    ProjectsModule(controller: projects),
    NetworkModule(),
    WebModule(opener: web, devices: webDevices(projects)),
    UpdatesModule(updates),
  ];

  /// Appareils des projets proposés par le navigateur IE.
  static WebDeviceSource webDevices(ProjectsController projects) => WebDeviceSource(
    load: projects.load,
    changes: projects,
    read: () => [
      for (final d in projects.search(''))
        if (IeBrowser.deviceAddress(d.ip, httpPort: d.httpPort, httpsPort: d.httpsPort) case final url?)
          (name: d.name, detail: '${d.kind.label} · ${projects.path(d.projectId)}', url: url),
    ],
  );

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
