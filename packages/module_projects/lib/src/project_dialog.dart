import 'package:material_ui/material_ui.dart';
import 'package:project_store/project_store.dart';

import 'projects_controller.dart';
import 'ui.dart';

/// Crée ou modifie un projet ; renvoie son id, ou `null` si annulé.
Future<String?> editProject(BuildContext context, ProjectsController c, {Project? project, String? parentId}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ProjectDialog(controller: c, project: project, parentId: project?.parentId ?? parentId),
    );

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({required this.controller, this.project, this.parentId});
  final ProjectsController controller;
  final Project? project;
  final String? parentId;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  late final _name = TextEditingController(text: widget.project?.name);
  late final _notes = TextEditingController(text: widget.project?.notes);
  late String? _parent = widget.controller.project(widget.parentId)?.id;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Donnez un nom au projet');
    final id = widget.project?.id ?? newId();
    try {
      await widget.controller.saveProject(Project(id: id, name: name, parentId: _parent, notes: _notes.text.trim()));
      if (mounted) Navigator.pop(context, id);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Enregistrement impossible : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    return AlertDialog(
      title: Text(
        p != null
            ? 'Modifier le projet'
            : _parent == null
            ? 'Nouveau projet'
            : 'Nouveau sous-projet',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledField(
                'Nom',
                _name,
                key: const Key('projectName'),
                autofocus: true,
                hint: 'Hôtel du Lac, Bâtiment A...',
                onSubmitted: _submit,
              ),
              if (widget.controller.projects.any((e) => e.id != p?.id)) ...[
                const SizedBox(height: 14),
                ProjectPicker(
                  controller: widget.controller,
                  label: 'Dans le projet',
                  rootLabel: 'Aucun (projet principal)',
                  value: _parent,
                  // Un projet ne peut pas être rangé dans lui-même.
                  exclude: p == null ? const {} : widget.controller.subtree(p.id),
                  onChanged: (v) => setState(() => _parent = v),
                ),
              ],
              const SizedBox(height: 14),
              LabeledField('Notes', _notes, maxLines: 3, hint: 'Client, adresse, contact...'),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(key: const Key('projectSave'), onPressed: _submit, child: const Text('Enregistrer')),
      ],
    );
  }
}
