import 'dart:io';

import 'package:dash_core/dash_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:net_config/net_config.dart';

import 'adapter_page.dart';
import 'apply_flow.dart';
import 'network_controller.dart';
import 'profile_page.dart';

/// Écran principal : cartes réseau du PC et profils.
class NetworkPage extends StatefulWidget {
  const NetworkPage({super.key, required this.controller, this.onRelaunched});
  final NetworkController controller;

  /// Appelé quand la copie administrateur a démarré (ferme l'app par défaut).
  final VoidCallback? onRelaunched;

  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> {
  NetworkController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.ensureLoaded();
  }

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    if (!c.supported) {
      return Scaffold(
        appBar: AppBar(title: const Text('Réseau')),
        body: const Center(
          child: Text('La configuration des cartes réseau est disponible sur Windows, macOS et Linux.'),
        ),
      );
    }
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 1100;
          final refresh = IconButton(
            key: const Key('refresh'),
            tooltip: 'Actualiser',
            onPressed: c.loading ? null : c.refresh,
            icon: const Icon(Icons.refresh),
          );
          if (wide) {
            return Scaffold(
              appBar: AppBar(title: const Text('Réseau'), actions: [refresh]),
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _adaptersList(context)),
                  SizedBox(
                    width: 400,
                    child: _profilesList(context, padding: const EdgeInsets.fromLTRB(0, 16, 16, 16)),
                  ),
                ],
              ),
            );
          }
          return DefaultTabController(
            length: 2,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Réseau'),
                actions: [refresh],
                bottom: TabBar(
                  tabs: [
                    const Tab(text: 'Cartes réseau'),
                    Tab(text: 'Profils (${c.profiles.length})'),
                  ],
                ),
              ),
              body: TabBarView(children: [_adaptersList(context), _profilesList(context)]),
            ),
          );
        },
      ),
    );
  }

  // ----- Cartes -----

  Widget _adaptersList(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (c.elevated == false) _elevationBanner(context),
        if (c.loading) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
        if (c.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SelectableText(c.error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (c.adapters.isEmpty && !c.loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Aucune carte réseau trouvée')),
          ),
        ResponsiveGrid(
          minColumnWidth: 340,
          maxColumns: 3,
          children: [for (final a in c.adapters) _adapterCard(context, a)],
        ),
      ],
    );
  }

  Widget _elevationBanner(BuildContext context) {
    final relaunch = c.backend?.relaunchElevated != null && Platform.isWindows;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.admin_panel_settings_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text(c.backend!.elevationHint)),
            if (relaunch) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(
                key: const Key('relaunchAdmin'),
                onPressed: () async {
                  if (await c.relaunchElevated()) {
                    (widget.onRelaunched ?? () => exit(0))();
                  } else if (mounted) {
                    _snack('Relance en administrateur annulée');
                  }
                },
                child: const Text('Relancer en administrateur'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _adapterCard(BuildContext context, NetAdapter a) {
    final theme = Theme.of(context);
    final busy = c.applyingId == a.id;
    final lines = [
      if (a.description != null) a.description!,
      [
        a.dhcp ? 'DHCP' : 'Statique',
        if (a.primary != null) '${a.primary}' else 'Pas d\'adresse',
        if (a.gateway != null) 'GW ${a.gateway}',
      ].join(' · '),
      if (a.dns.isNotEmpty) 'DNS ${a.dns.join(', ')}',
      if (a.mac != null) a.mac!,
      if (a.note != null) a.note!,
    ];
    return Card(
      key: ValueKey('adapter-${a.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdapterPage(controller: c, adapter: a),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (busy) const LinearProgressIndicator(),
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              leading: CircleAvatar(
                backgroundColor: a.connected
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                child: Icon(adapterIcon(a)),
              ),
              title: Text(a.name, style: theme.textTheme.titleMedium),
              subtitle: Text(lines.join('\n')),
              trailing: Chip(
                label: Text(a.connected ? 'Connectée' : 'Déconnectée'),
                visualDensity: VisualDensity.compact,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  if (c.profiles.isNotEmpty && a.configurable)
                    PopupMenuButton<NetProfile>(
                      key: Key('profilesFor-${a.id}'),
                      tooltip: 'Appliquer un profil',
                      onSelected: (p) => confirmAndApply(context, c, a, p.settings, profileName: p.name),
                      itemBuilder: (_) => [
                        for (final p in c.profiles)
                          PopupMenuItem(
                            value: p,
                            child: ListTile(title: Text(p.name), subtitle: Text(p.settings.summary)),
                          ),
                      ],
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [Icon(Icons.bookmarks_outlined, size: 18), SizedBox(width: 6), Text('Profil')],
                        ),
                      ),
                    ),
                  if (a.configurable && !a.dhcp)
                    TextButton.icon(
                      key: Key('dhcp-${a.id}'),
                      onPressed: () => confirmAndApply(context, c, a, const IpSettings.dhcp()),
                      icon: const Icon(Icons.autorenew, size: 18),
                      label: const Text('Passer en DHCP'),
                    ),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AdapterPage(controller: c, adapter: a),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Modifier'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----- Profils -----

  Widget _profilesList(BuildContext context, {EdgeInsets padding = const EdgeInsets.all(16)}) {
    final theme = Theme.of(context);
    return ListView(
      padding: padding,
      children: [
        Row(
          children: [
            Expanded(child: Text('Profils', style: theme.textTheme.titleMedium)),
            PopupMenuButton<String>(
              tooltip: 'Importer / exporter',
              onSelected: (v) async {
                if (v == 'export') {
                  await Clipboard.setData(ClipboardData(text: c.exportProfiles()));
                  if (mounted) _snack('${c.profiles.length} profil(s) copiés dans le presse-papiers');
                } else {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  try {
                    final n = await c.importProfiles(data?.text ?? '');
                    if (mounted) _snack('$n profil(s) importés');
                  } on Object {
                    if (mounted) _snack('Le presse-papiers ne contient pas de profils DashTools');
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'export', child: Text('Copier les profils (export)')),
                PopupMenuItem(value: 'import', child: Text('Coller des profils (import)')),
              ],
            ),
            const SizedBox(width: 4),
            FilledButton.tonalIcon(
              key: const Key('newProfile'),
              onPressed: () => _openProfile(
                NetProfile(id: c.newProfileId(), name: '', settings: const IpSettings.dhcp()),
                isNew: true,
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nouveau'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (c.profiles.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Enregistrez vos configurations habituelles (bureau, labo caméras, chantier...) pour les appliquer en un clic.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
        for (final p in c.profiles) Padding(padding: const EdgeInsets.only(bottom: 8), child: _profileCard(context, p)),
      ],
    );
  }

  void _openProfile(NetProfile p, {bool isNew = false}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProfilePage(controller: c, initial: p, isNew: isNew),
    ),
  );

  Future<void> _applyProfile(NetProfile p, {bool choose = false}) async {
    final preferred = choose ? null : c.adapterNamed(p.adapterName);
    final target = preferred != null && preferred.configurable ? preferred : await pickAdapter(context, c, p);
    if (target == null || !mounted) return;
    await confirmAndApply(context, c, target, p.settings, profileName: p.name);
  }

  Widget _profileCard(BuildContext context, NetProfile p) {
    final theme = Theme.of(context);
    return Card(
      key: ValueKey('profile-${p.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Icon(
              p.settings.dhcp ? Icons.autorenew : Icons.edit_location_alt_outlined,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: theme.textTheme.titleSmall),
                  Text(p.settings.summary, style: theme.textTheme.bodySmall),
                  if (p.adapterName != null) Text('Carte : ${p.adapterName}', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            if (MediaQuery.sizeOf(context).width < 600)
              IconButton.filledTonal(
                key: Key('applyProfile-${p.id}'),
                tooltip: 'Appliquer',
                onPressed: c.applyingId != null ? null : () => _applyProfile(p),
                icon: const Icon(Icons.play_arrow),
              )
            else
              FilledButton.tonal(
                key: Key('applyProfile-${p.id}'),
                onPressed: c.applyingId != null ? null : () => _applyProfile(p),
                child: const Text('Appliquer'),
              ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'other':
                    await _applyProfile(p, choose: true);
                  case 'edit':
                    _openProfile(p);
                  case 'copy':
                    _openProfile(
                      NetProfile(
                        id: c.newProfileId(),
                        name: '${p.name} (copie)',
                        settings: p.settings,
                        adapterName: p.adapterName,
                      ),
                      isNew: true,
                    );
                  case 'delete':
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        content: Text('Supprimer le profil « ${p.name} » ?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
                        ],
                      ),
                    );
                    if (ok == true) await c.deleteProfile(p);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'other', child: Text('Appliquer sur une autre carte...')),
                PopupMenuItem(value: 'edit', child: Text('Modifier')),
                PopupMenuItem(value: 'copy', child: Text('Dupliquer')),
                PopupMenuItem(value: 'delete', child: Text('Supprimer')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
