import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:net_config/net_config.dart';

import 'ip_settings_form.dart';
import 'network_controller.dart';

/// Création / modification d'un profil.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.controller, required this.initial, this.isNew = false});
  final NetworkController controller;
  final NetProfile initial;
  final bool isNew;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _form = IpSettingsFormController(widget.initial.settings);
  late String? _adapter = widget.initial.adapterName;

  NetworkController get c => widget.controller;

  @override
  void dispose() {
    _name.dispose();
    _form.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final settings = _form.value;
    final problems = [
      if (name.isEmpty) 'Donnez un nom au profil',
      if (c.profiles.any((p) => p.name == name && p.id != widget.initial.id)) 'Un profil « $name » existe déjà',
      ...settings.validate(),
    ];
    if (problems.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(problems.join('\n')), backgroundColor: Theme.of(context).colorScheme.error),
      );
      return;
    }
    await c.saveProfile(NetProfile(id: widget.initial.id, name: name, settings: settings, adapterName: _adapter));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final a in c.adapters) a.name, ?widget.initial.adapterName}.toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.isNew ? 'Nouveau profil' : 'Modifier « ${widget.initial.name} »')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DashContentWidth(
            maxWidth: 560,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('profileName'),
                      controller: _name,
                      autofocus: widget.isNew,
                      decoration: const InputDecoration(
                        labelText: 'Nom du profil',
                        hintText: 'Bureau, Labo caméras, Chantier...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      initialValue: _adapter,
                      decoration: const InputDecoration(
                        labelText: 'Carte préférée (facultatif)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Choisir à chaque application')),
                        for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
                      ],
                      onChanged: (v) => setState(() => _adapter = v),
                    ),
                    const SizedBox(height: 16),
                    IpSettingsForm(controller: _form),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        key: const Key('saveProfile'),
                        onPressed: _save,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Enregistrer'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
