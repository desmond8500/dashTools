import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:project_store/project_store.dart';

import 'projects_controller.dart';
import 'ui.dart';

/// Demande le mot de passe maître si besoin (ou sa création la première fois).
/// Renvoie `false` si l'utilisateur annule.
Future<bool> ensureUnlocked(BuildContext context, ProjectsController c) async {
  if (c.unlocked) return true;
  return await showDialog<bool>(
        context: context,
        builder: (_) => _MasterDialog(controller: c, mode: c.hasVault ? _Mode.unlock : _Mode.create),
      ) ??
      false;
}

Future<void> changeMasterPassword(BuildContext context, ProjectsController c) => showDialog<bool>(
  context: context,
  builder: (_) => _MasterDialog(controller: c, mode: _Mode.change),
);

enum _Mode { create, unlock, change }

class _MasterDialog extends StatefulWidget {
  const _MasterDialog({required this.controller, required this.mode});
  final ProjectsController controller;
  final _Mode mode;

  @override
  State<_MasterDialog> createState() => _MasterDialogState();
}

class _MasterDialogState extends State<_MasterDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;

  _Mode get mode => widget.mode;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (mode != _Mode.unlock) {
      final issue = _next.text.length < Vault.minMasterLength
          ? 'Au moins ${Vault.minMasterLength} caractères'
          : _next.text != _confirm.text
          ? 'Les deux saisies sont différentes'
          : null;
      if (issue != null) return setState(() => _error = issue);
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await switch (mode) {
        _Mode.create => widget.controller.createVault(_next.text),
        _Mode.unlock => widget.controller.unlock(_current.text),
        _Mode.change => widget.controller.changeMaster(_current.text, _next.text),
      };
      if (mounted) Navigator.pop(context, true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotten() async {
    final ok = await confirmDialog(
      context,
      title: 'Mot de passe maître oublié',
      text:
          'Il est impossible de le retrouver. Vous pouvez repartir avec un nouveau mot de passe maître : '
          'tous les mots de passe enregistrés et le compte cloud Imou seront effacés. Les projets, les appareils et leurs '
          'caractéristiques sont conservés.',
      action: 'Effacer les mots de passe',
      danger: true,
    );
    if (!ok) return;
    try {
      await widget.controller.resetVault();
      if (mounted) Navigator.pop(context, false);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(switch (mode) {
        _Mode.create => 'Choisir un mot de passe maître',
        _Mode.unlock => 'Déverrouiller les mots de passe',
        _Mode.change => 'Changer le mot de passe maître',
      }),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (mode == _Mode.create)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Il chiffre les mots de passe de tous vos appareils sur ce poste. Notez-le : '
                    'en cas d\'oubli, personne ne peut le retrouver.',
                    style: text.bodyMedium,
                  ),
                ),
              if (mode != _Mode.create) ...[
                LabeledField(
                  mode == _Mode.change ? 'Mot de passe maître actuel' : 'Mot de passe maître',
                  _current,
                  key: const Key('master'),
                  password: true,
                  autofocus: true,
                  onSubmitted: mode == _Mode.unlock ? _submit : null,
                ),
                const SizedBox(height: 12),
              ],
              if (mode != _Mode.unlock) ...[
                LabeledField(
                  mode == _Mode.change ? 'Nouveau mot de passe maître' : 'Mot de passe maître',
                  _next,
                  key: const Key('masterNew'),
                  password: true,
                  autofocus: mode == _Mode.create,
                ),
                const SizedBox(height: 12),
                LabeledField(
                  'Confirmer',
                  _confirm,
                  key: const Key('masterConfirm'),
                  password: true,
                  onSubmitted: _submit,
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              if (_busy) const LinearProgressIndicator(color: DashTheme.green),
              if (mode == _Mode.unlock)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _busy ? null : _forgotten,
                    child: const Text('Mot de passe maître oublié ?'),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(
          key: const Key('masterSubmit'),
          onPressed: _busy ? null : _submit,
          child: Text(mode == _Mode.unlock ? 'Déverrouiller' : 'Enregistrer'),
        ),
      ],
    );
  }
}
