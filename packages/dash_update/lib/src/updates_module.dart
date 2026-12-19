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
  String get description => 'Version installée, nouvelles versions publiées et installation automatique.';

  @override
  IconData get icon => Icons.system_update_alt;

  @override
  Color get accent => const Color(0xFFF59E0B);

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
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Mises à jour', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 16),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: UpdatePanel(controller: widget.controller),
        ),
      ),
    ],
  );
}
