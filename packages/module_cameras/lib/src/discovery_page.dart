import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_ie/web_ie.dart';

import 'camera_detail_page.dart';
import 'camera_panel.dart';
import 'camera_registry.dart';
import 'discovery_controller.dart';
import 'imou_cloud_page.dart';

/// Page Caméras : recherche, appareils détectés et détails de la caméra.
///
/// Grand écran : trois colonnes (maquette « Tableau de bord des caméras »).
/// Recherche et appareils se réduisent en colonnes étroites, et les détails
/// s'affichent en plein écran (navigation masquée).
/// Écran moyen : recherche + liste, la fiche s'ouvre en plein écran.
/// Mobile : tout en une colonne.
class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({super.key, required this.controller, this.registry, this.imouCloud, this.web, this.prefs});
  final DiscoveryController controller;
  final CameraRegistry? registry;
  final ImouCloudStore? imouCloud;
  final WebOpener? web;

  /// Mémorise les panneaux réduits ; en mémoire seulement si `null`.
  final DashPrefs? prefs;

  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}

class _DiscoveryPageState extends State<DiscoveryPage> {
  late final _rangeCtrl = TextEditingController(text: widget.controller.rangesText);
  DiscoveredCamera? _selected;
  bool _fullscreen = false;

  static const _searchKey = 'camerasSearchCompact';
  static const _resultsKey = 'camerasResultsCompact';
  late final _prefs = widget.prefs ?? DashPrefs();
  bool get _searchCompact => _prefs.flag(_searchKey);
  bool get _resultsCompact => _prefs.flag(_resultsKey);

  void _toggle(String key) => setState(() => _prefs.setFlag(key, !_prefs.flag(key)));

  void _setFullscreen(bool value) {
    if (_fullscreen == value) return;
    setState(() => _fullscreen = value);
    DashFullscreenNotification(value).dispatch(context);
  }

  /// Échap quitte le plein écran, sauf si un dialogue est ouvert par-dessus.
  bool _onKey(KeyEvent e) {
    if (!_fullscreen || e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    _setFullscreen(false);
    return true;
  }

  /// La caméra affichée peut disparaître des résultats.
  void _onResults() {
    if (_fullscreen && !c.cameras.contains(_selected)) _setFullscreen(false);
  }

  DiscoveryController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    c.addListener(_onResults);
    widget.registry?.load(); // noms des caméras déjà enregistrées
    c.loadLocalRanges().then((_) {
      if (mounted && _rangeCtrl.text.isEmpty) _rangeCtrl.text = c.rangesText;
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    c.removeListener(_onResults);
    _rangeCtrl.dispose();
    super.dispose();
  }

  void _search() {
    c.rangesText = _rangeCtrl.text;
    setState(() => _selected = null);
    c.start();
    if (c.error != null && _searchCompact) _toggle(_searchKey); // l'erreur s'affiche dans la carte
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, widget.registry?.changes]),
      builder: (context, _) => PopScope(
        canPop: !_fullscreen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _setFullscreen(false);
        },
        child: _scaffold(context),
      ),
    );
  }

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      appBar: _fullscreen
          ? null
          : AppBar(
              title: const Text('Caméras'),
              actions: [
                if (widget.imouCloud case final store?)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: OutlinedButton.icon(
                      key: const Key('imouCloud'),
                      onPressed: () => ImouCloudPage.open(context, store),
                      icon: const Icon(Icons.cloud_outlined),
                      label: const Text('Cloud Imou'),
                    ),
                  ),
              ],
            ),
      body: LayoutBuilder(
        builder: (context, box) {
          final selected = c.cameras.contains(_selected) ? _selected : null;
          if (_fullscreen && selected != null) {
            return Padding(padding: const EdgeInsets.all(16), child: _details(context, selected));
          }
          if (box.maxWidth >= 1000) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_searchCompact)
                    _searchStrip(context)
                  else
                    SizedBox(width: box.maxWidth >= 1300 ? 320 : 280, child: _searchPanel(context, fill: true)),
                  const SizedBox(width: 12),
                  if (_resultsCompact)
                    _resultsStrip(context, selected)
                  else
                    Expanded(flex: 4, child: _resultsPanel(context, inline: true, selected: selected)),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 5,
                    child: selected == null ? const _Panel(child: _EmptyDetails()) : _details(context, selected),
                  ),
                ],
              ),
            );
          }
          if (box.maxWidth >= 700) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_searchCompact)
                    _searchStrip(context)
                  else
                    SizedBox(width: 280, child: _searchPanel(context, fill: true)),
                  const SizedBox(width: 12),
                  Expanded(child: _resultsPanel(context, inline: false)),
                ],
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              _searchPanel(context, fill: false),
              const SizedBox(height: 12),
              _resultsPanel(context, inline: false, scroll: false),
            ],
          );
        },
      ),
    );
  }

  /// Colonne des détails, normale ou plein écran. La clé globale garde la
  /// connexion et la saisie en cours quand on passe de l'une à l'autre.
  Widget _details(BuildContext context, DiscoveredCamera cam) => _Panel(
    child: CameraPanel(
      key: GlobalObjectKey(cam),
      camera: cam,
      registry: widget.registry,
      imouCloud: widget.imouCloud,
      web: widget.web,
      onChanged: () => setState(() {}),
      onMore: () => _openPage(context, cam),
      fullscreen: _fullscreen,
      onToggleFullscreen: () => _setFullscreen(!_fullscreen),
    ),
  );

  /// Recherche réduite : agrandir, et lancer ou arrêter la recherche.
  Widget _searchStrip(BuildContext context) => _Strip(
    toggleKey: const Key('searchToggle'),
    tooltip: 'Agrandir la recherche',
    onExpand: () => _toggle(_searchKey),
    children: [
      RotatedBox(quarterTurns: 3, child: Text('Recherche', style: Theme.of(context).textTheme.titleMedium)),
      const Spacer(),
      c.running
          ? IconButton.outlined(tooltip: 'Arrêter', onPressed: c.stop, icon: const Icon(Icons.stop))
          : IconButton.filled(
              key: const Key('search'),
              tooltip: 'Rechercher',
              onPressed: _search,
              icon: const Icon(Icons.search),
            ),
    ],
  );

  /// Appareils réduits : une icône et la fin de l'adresse IP par caméra.
  Widget _resultsStrip(BuildContext context, DiscoveredCamera? selected) => _Strip(
    toggleKey: const Key('resultsToggle'),
    tooltip: 'Agrandir les appareils détectés',
    onExpand: () => _toggle(_resultsKey),
    children: [
      _count(context),
      const SizedBox(height: 10),
      if (c.running)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: DashTheme.green),
          ),
        ),
      Expanded(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            for (final cam in c.cameras)
              _CameraDot(
                camera: cam,
                name: cam.displayName ?? widget.registry?.savedName(cam),
                selected: cam == selected,
                onTap: () => setState(() => _selected = cam),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _count(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    decoration: BoxDecoration(color: DashTheme.greenTint, borderRadius: BorderRadius.circular(20)),
    child: Text(
      '${c.cameras.length}',
      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: DashTheme.greenDark, fontWeight: FontWeight.w700),
    ),
  );

  Future<void> _openPage(BuildContext context, DiscoveredCamera cam) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CameraDetailPage(camera: cam, registry: widget.registry, imouCloud: widget.imouCloud, web: widget.web),
      ),
    );
    if (mounted) setState(() {}); // nom ou adresse peut-être modifiés
  }

  Widget _searchPanel(BuildContext context, {required bool fill}) {
    final theme = Theme.of(context);
    Widget check(String label, bool value, ValueChanged<bool> onChanged) => CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      title: Text(label, style: Theme.of(context).textTheme.bodyLarge),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
      visualDensity: VisualDensity.compact,
    );
    final button = c.running
        ? OutlinedButton.icon(onPressed: c.stop, icon: const Icon(Icons.stop), label: const Text('Arrêter'))
        : FilledButton.icon(
            key: const Key('search'),
            onPressed: _search,
            style: FilledButton.styleFrom(
              textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.search, size: 24),
            label: const Text('Rechercher'),
          );
    final header = Row(
      children: [
        Expanded(child: Text('Recherche', style: theme.textTheme.titleLarge)),
        _CollapseButton(
          key: const Key('searchToggle'),
          label: 'la recherche',
          vertical: !fill,
          collapsed: _searchCompact,
          onPressed: () => _toggle(_searchKey),
        ),
      ],
    );
    final fields = [
      header,
      const SizedBox(height: 16),
      _Label('Plage IP'),
      TextField(
        key: const Key('ranges'),
        controller: _rangeCtrl,
        enabled: c.useScan,
        decoration: const InputDecoration(
          hintText: '192.168.1.1-254',
          helperText: 'CIDR, plage ou adresse unique.',
          isDense: true,
        ),
        onChanged: (v) => c.rangesText = v,
        onSubmitted: (_) => _search(),
      ),
      const SizedBox(height: 18),
      Text('Méthodes', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      check('Scan de plage', c.useScan, (v) => c.update((c) => c.useScan = v)),
      check('SADP (réseau local)', c.useSadp, (v) => c.update((c) => c.useSadp = v)),
      check('ONVIF (réseau local)', c.useOnvif, (v) => c.update((c) => c.useOnvif = v)),
      check('Dahua / Imou (local)', c.useDahua, (v) => c.update((c) => c.useDahua = v)),
      const SizedBox(height: 12),
      Text('Fabricants', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      for (final v in Vendor.brands)
        check(
          v.label,
          c.vendors.contains(v),
          (sel) => c.update((c) => c.vendors = sel ? {...c.vendors, v} : ({...c.vendors}..remove(v))),
        ),
      check('Autres ONVIF', c.showOther, (v) => c.update((c) => c.showOther = v)),
    ];
    final error = [
      if (c.error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(c.error!, style: TextStyle(color: theme.colorScheme.error)),
        ),
    ];
    if (!fill) {
      return _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_searchCompact) ...[
              header,
              if (c.useScan && c.rangesText.isNotEmpty)
                Text(
                  c.rangesText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ] else
              ...fields,
            ...error,
            const SizedBox(height: 16),
            button,
          ],
        ),
      );
    }
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: fields),
          ),
          ...error,
          const SizedBox(height: 12),
          SizedBox(height: 52, child: button),
        ],
      ),
    );
  }

  Widget _resultsPanel(BuildContext context, {required bool inline, DiscoveredCamera? selected, bool scroll = true}) {
    final theme = Theme.of(context);
    final header = Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(child: Text('Appareils détectés', style: theme.textTheme.titleLarge)),
              const SizedBox(width: 10),
              _count(context),
            ],
          ),
        ),
        if (widget.registry != null && c.cameras.isNotEmpty)
          IconButton(
            key: const Key('saveAll'),
            tooltip: 'Tout enregistrer dans un projet',
            visualDensity: VisualDensity.compact,
            onPressed: c.running ? null : () => widget.registry!.save(context, c.cameras),
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
        if (inline || !scroll)
          _CollapseButton(
            key: const Key('resultsToggle'),
            label: 'les appareils détectés',
            vertical: !scroll,
            collapsed: _resultsCompact,
            onPressed: () => _toggle(_resultsKey),
          ),
      ],
    );
    if (!scroll && _resultsCompact) return _Panel(child: header);
    final items = [
      for (final cam in c.cameras)
        _CameraTile(
          camera: cam,
          name: cam.displayName ?? widget.registry?.savedName(cam),
          selected: inline && cam == selected,
          onTap: () => inline ? setState(() => _selected = cam) : _openPage(context, cam),
        ),
    ];
    final body = <Widget>[
      header,
      const SizedBox(height: 14),
      _status(context),
      for (final w in c.warnings)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(w, style: theme.textTheme.bodySmall),
        ),
      if (c.cameras.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              c.running ? 'Recherche en cours...' : 'Aucun appareil pour l\'instant',
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      ...items,
    ];
    return _Panel(
      child: scroll
          ? ListView(padding: EdgeInsets.zero, children: body)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
    );
  }

  /// Bandeau d'état : progression pendant la recherche, résumé à la fin.
  Widget _status(BuildContext context) {
    final p = c.progress;
    if (!c.running && p == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final done = !c.running;
    final text = done
        ? 'Recherche terminée · ${p!.total} adresse${p.total > 1 ? 's' : ''} analysée${p.total > 1 ? 's' : ''}'
        : p == null
        ? 'Recherche sur le réseau local...'
        : '${p.done} / ${p.total} adresses scannées · ${c.cameras.length} appareil(s)';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: DashTheme.greenTint, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              done
                  ? const Icon(Icons.check, color: DashTheme.green)
                  : const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: DashTheme.green),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.titleSmall?.copyWith(color: DashTheme.greenDark, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (!done && p != null) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: p.ratio, color: DashTheme.green, backgroundColor: Colors.white),
          ],
        ],
      ),
    );
  }
}

/// Panneau blanc à coins arrondis (colonnes de la page).
class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}

/// Réduit un panneau : en colonne étroite, ou à son titre ([vertical], mobile).
class _CollapseButton extends StatelessWidget {
  const _CollapseButton({
    super.key,
    required this.label,
    required this.vertical,
    required this.collapsed,
    required this.onPressed,
  });

  final String label;
  final bool vertical;
  final bool collapsed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '${collapsed ? 'Agrandir' : 'Réduire'} $label',
    visualDensity: VisualDensity.compact,
    onPressed: onPressed,
    icon: Icon(
      !vertical
          ? Icons.keyboard_double_arrow_left
          : collapsed
          ? Icons.expand_more
          : Icons.expand_less,
    ),
  );
}

/// Panneau réduit en colonne étroite, bouton d'agrandissement en haut.
class _Strip extends StatelessWidget {
  const _Strip({required this.toggleKey, required this.tooltip, required this.onExpand, required this.children});

  final Key toggleKey;
  final String tooltip;
  final VoidCallback onExpand;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 72,
    child: Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        child: Column(
          children: [
            IconButton(
              key: toggleKey,
              tooltip: tooltip,
              onPressed: onExpand,
              icon: const Icon(Icons.keyboard_double_arrow_right),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// Caméra dans la colonne réduite.
class _CameraDot extends StatelessWidget {
  const _CameraDot({required this.camera, this.name, required this.selected, required this.onTap});

  final DiscoveredCamera camera;
  final String? name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Tooltip(
      message: [?name, camera.ip, camera.vendor.label].join(' · '),
      child: Material(
        color: DashTheme.greenTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? DashTheme.green : Colors.transparent, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                const Icon(Icons.videocam_outlined, color: DashTheme.greenDark),
                Text(
                  '.${camera.ip.split('.').last}',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: DashTheme.greenDark, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
  );
}

class _CameraTile extends StatelessWidget {
  const _CameraTile({required this.camera, this.name, required this.selected, required this.onTap});

  final DiscoveredCamera camera;

  /// Titre de la ligne ; l'adresse IP si la caméra n'a pas de nom connu.
  final String? name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cam = camera;
    final sub = [
      if (name != null) cam.ip,
      cam.vendor.label,
      if (cam.model != null) cam.model!,
      cam.sources.map((s) => s.label).join(' + '),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? DashTheme.greenTint.withValues(alpha: 0.6) : theme.colorScheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? DashTheme.green : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: DashTheme.greenTint, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.videocam_outlined, color: DashTheme.green, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name ?? cam.ip,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (cam.activated == false)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Chip(label: const Text('Non activée'), backgroundColor: theme.colorScheme.errorContainer),
                  ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyDetails extends StatelessWidget {
  const _EmptyDetails();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Détails de la caméra', style: theme.textTheme.titleLarge),
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.videocam_outlined, size: 48, color: theme.colorScheme.outline),
                const SizedBox(height: 12),
                Text(
                  'Sélectionnez une caméra dans la liste.',
                  style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
