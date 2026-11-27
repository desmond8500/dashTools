import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';

import 'camera_detail_page.dart';
import 'discovery_controller.dart';

class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({super.key, required this.controller});
  final DiscoveryController controller;

  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}

class _DiscoveryPageState extends State<DiscoveryPage> {
  late final _rangeCtrl = TextEditingController(text: widget.controller.rangesText);

  DiscoveryController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.loadLocalRanges().then((_) {
      if (mounted && _rangeCtrl.text.isEmpty) _rangeCtrl.text = c.rangesText;
    });
  }

  @override
  void dispose() {
    _rangeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Caméras')),
        body: LayoutBuilder(
          builder: (context, box) {
            final status = [
              if (c.running || c.progress != null) _progress(context),
              if (c.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(c.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              for (final w in c.warnings) Text(w, style: Theme.of(context).textTheme.bodySmall),
            ];
            // Grand écran : panneau de recherche à gauche, résultats en grille à droite.
            if (box.maxWidth >= 1000) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 400,
                    child: ListView(padding: const EdgeInsets.all(16), children: [_searchCard(context), ...status]),
                  ),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.fromLTRB(0, 16, 16, 16), children: [_results(context)]),
                  ),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [_searchCard(context), const SizedBox(height: 12), ...status, _results(context)],
            );
          },
        ),
      ),
    );
  }

  Widget _searchCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('ranges'),
              controller: _rangeCtrl,
              enabled: c.useScan,
              decoration: const InputDecoration(
                labelText: 'Plages IP à scanner',
                hintText: '192.168.1.0/24, 10.0.0.10-50',
                helperText: 'CIDR, début-fin ou adresse seule, séparés par des virgules',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => c.rangesText = v,
            onSubmitted: (v) {
              c.rangesText = v;
              c.start();
            },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilterChip(
                  label: const Text('Scan de plage'),
                  selected: c.useScan,
                  onSelected: (v) => c.update((c) => c.useScan = v),
                ),
                FilterChip(
                  label: const Text('SADP (réseau local)'),
                  selected: c.useSadp,
                  onSelected: (v) => c.update((c) => c.useSadp = v),
                ),
                FilterChip(
                  label: const Text('ONVIF (réseau local)'),
                  selected: c.useOnvif,
                  onSelected: (v) => c.update((c) => c.useOnvif = v),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in [Vendor.hikvision, Vendor.honeywell])
                  FilterChip(
                    label: Text(v.label),
                    selected: c.vendors.contains(v),
                    onSelected: (sel) =>
                        c.update((c) => c.vendors = sel ? {...c.vendors, v} : ({...c.vendors}..remove(v))),
                  ),
                FilterChip(
                  label: const Text('Autres ONVIF'),
                  selected: c.showOther,
                  onSelected: (v) => c.update((c) => c.showOther = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: c.running
                  ? OutlinedButton.icon(onPressed: c.stop, icon: const Icon(Icons.stop), label: const Text('Arrêter'))
                  : FilledButton.icon(
                      key: const Key('search'),
                      onPressed: () {
                        c.rangesText = _rangeCtrl.text;
                        c.start();
                      },
                      icon: const Icon(Icons.search),
                      label: const Text('Rechercher'),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progress(BuildContext context) {
    final p = c.progress;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: p == null ? null : (c.running ? p.ratio : 1)),
          const SizedBox(height: 4),
          Text(
            p == null
                ? 'Recherche sur le réseau local...'
                : '${p.done} / ${p.total} adresses scannées · ${c.cameras.length} appareil(s)',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context) {
    if (c.cameras.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(c.running ? 'Recherche en cours...' : 'Aucun appareil pour l\'instant')),
      );
    }
    return ResponsiveGrid(
      minColumnWidth: 340,
      children: [
        for (final cam in c.cameras)
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: CircleAvatar(child: Text(cam.vendor.label.substring(0, 1))),
              title: Text(cam.ip, style: Theme.of(context).textTheme.titleMedium),
              subtitle: Text(
                [
                  [cam.vendor.label, if (cam.model != null) cam.model!].join(' · '),
                  if (cam.mac != null) cam.mac!,
                  if (cam.serialNumber != null) 'S/N ${cam.serialNumber}',
                  'Via ${cam.sources.map((s) => s.label).join(' + ')}',
                ].join('\n'),
              ),
              isThreeLine: true,
              trailing: cam.activated == false
                  ? Chip(
                      label: const Text('Non activée'),
                      backgroundColor: Theme.of(context).colorScheme.errorContainer,
                    )
                  : const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CameraDetailPage(camera: cam))),
            ),
          ),
      ],
    );
  }
}
