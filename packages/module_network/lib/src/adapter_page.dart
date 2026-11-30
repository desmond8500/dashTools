import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:net_config/net_config.dart';

import 'apply_flow.dart';
import 'ip_settings_form.dart';
import 'network_controller.dart';
import 'profile_page.dart';

/// Modification de la configuration IPv4 d'une carte.
class AdapterPage extends StatefulWidget {
  const AdapterPage({super.key, required this.controller, required this.adapter});
  final NetworkController controller;
  final NetAdapter adapter;

  @override
  State<AdapterPage> createState() => _AdapterPageState();
}

class _AdapterPageState extends State<AdapterPage> {
  late final _form = IpSettingsFormController(widget.adapter.settings);

  NetworkController get c => widget.controller;

  /// Version à jour de la carte après relecture.
  NetAdapter get adapter => c.adapters.where((a) => a.id == widget.adapter.id).firstOrNull ?? widget.adapter;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final a = adapter;
        final busy = c.applyingId == a.id;
        return Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              if (c.profiles.isNotEmpty)
                PopupMenuButton<NetProfile>(
                  key: const Key('loadProfile'),
                  tooltip: 'Charger un profil',
                  icon: const Icon(Icons.bookmarks_outlined),
                  onSelected: (p) => _form.load(p.settings),
                  itemBuilder: (_) => [
                    for (final p in c.profiles)
                      PopupMenuItem(
                        value: p,
                        child: ListTile(title: Text(p.name), subtitle: Text(p.settings.summary)),
                      ),
                  ],
                ),
            ],
          ),
          body: AbsorbPointer(
            absorbing: busy,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (busy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
                DashContentWidth(
                  maxWidth: 1000,
                  child: ResponsiveGrid(
                    minColumnWidth: 400,
                    maxColumns: 2,
                    weights: const [1, 2],
                    children: [_info(context, a), _edit(context, a)],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _info(BuildContext context, NetAdapter a) {
    final t = Theme.of(context).textTheme;
    final rows = <(String, String?)>[
      ('Description', a.description),
      ('Type', a.kind.label),
      ('État', a.connected ? 'Connectée' : 'Déconnectée'),
      ('MAC', a.mac),
      ('Mode', a.dhcp ? 'DHCP' : 'Statique'),
      ('Adresses', a.addresses.join(', ')),
      ('Passerelle', a.gateway),
      ('DNS', a.dns.isEmpty ? null : '${a.dns.join(', ')}${a.dhcp && a.dnsAuto ? ' (DHCP)' : ''}'),
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Configuration actuelle', style: t.titleMedium),
            const SizedBox(height: 12),
            for (final (k, v) in rows)
              if (v != null && v.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 100, child: Text(k, style: t.bodySmall)),
                      Expanded(child: SelectableText(v)),
                    ],
                  ),
                ),
            if (a.note != null) ...[
              const SizedBox(height: 8),
              Text(a.note!, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _edit(BuildContext context, NetAdapter a) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Nouvelle configuration', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            IpSettingsForm(controller: _form),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => _form.load(a.settings),
                  icon: const Icon(Icons.undo),
                  label: const Text('Valeurs actuelles'),
                ),
                OutlinedButton.icon(
                  key: const Key('saveAsProfile'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProfilePage(
                        controller: c,
                        initial: NetProfile(id: c.newProfileId(), name: '', settings: _form.value, adapterName: a.name),
                        isNew: true,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Enregistrer comme profil'),
                ),
                FilledButton.icon(
                  key: const Key('apply'),
                  onPressed: a.configurable ? () => confirmAndApply(context, c, a, _form.value) : null,
                  icon: const Icon(Icons.check),
                  label: const Text('Appliquer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
