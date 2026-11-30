import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:module_network/module_network.dart';

void main() => runApp(DashToolsApp());

class DashToolsApp extends StatelessWidget {
  DashToolsApp({super.key});

  /// Ajouter ici les prochains modules.
  final List<DashModule> modules = [CamerasModule(), NetworkModule()];

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'DashTools',
        debugShowCheckedModeBanner: false,
        theme: DashTheme.light(),
        darkTheme: DashTheme.dark(),
        home: DashShell(title: 'DashTools', modules: modules),
      );
}
