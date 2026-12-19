import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';

import 'update_controller.dart';
import 'update_ui.dart';

/// Page « Mises à jour » de l'accueil.
class UpdatesModule extends DashModule {
  const UpdatesModule(this.controller);

  final UpdateController controller;

  @override
  String get id => 'updates';

  @override
  String get title => 'Mises à jour';

  @override
  String get description => 'Vérifier et installer les nouvelles versions.';

  @override
  IconData get icon => Icons.system_update_alt;

  @override
  Color get accent => const Color(0xFF8B5CF6);

  @override
  String get shortDescription => 'Vérifier et installer les versions.';

  @override
  String get actionLabel => 'Vérifier les mises à jour';

  @override
  ImageProvider get illustration => const AssetImage('assets/illustration.png', package: 'dash_update');

  @override
  Widget buildPage(BuildContext context) => _UpdatesPage(controller: controller);
}

class _UpdatesPage extends StatefulWidget {
  const _UpdatesPage({required this.controller});

  final UpdateController controller;

  @override
  State<_UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<_UpdatesPage> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadCurrent().ignore();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mises à jour')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: UpdatePanel(controller: widget.controller),
          ),
        ),
      ],
    ),
  );
}
