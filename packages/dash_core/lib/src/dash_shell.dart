import 'package:material_ui/material_ui.dart';

import 'dash_logo.dart';
import 'dash_module.dart';
import 'dash_prefs.dart';
import 'dash_theme.dart';
import 'responsive_grid.dart';

/// Contenu placé en haut de l'accueil (ex. état du réseau) ; [openModule]
/// ouvre un module par son id et renvoie `false` s'il n'est pas disponible.
typedef DashHomeHeaderBuilder = Widget Function(BuildContext context, bool Function(String id)? openModule);

/// Envoyée par une page pour masquer (ou rétablir) la navigation autour d'elle.
class DashFullscreenNotification extends Notification {
  const DashFullscreenNotification(this.fullscreen);
  final bool fullscreen;
}

/// Coquille de l'application : accueil + navigation entre modules.
///
/// Écran large (desktop, tablette) : barre latérale bleu nuit avec le logo et
/// la version, que l'on peut réduire aux icônes. Écran étroit (mobile) : barre de navigation en bas.
class DashShell extends StatefulWidget {
  const DashShell({super.key, required this.title, required this.modules, this.version, this.homeHeader, this.prefs});

  final String title;
  final List<DashModule> modules;

  /// Version affichée en bas de la barre latérale (« v0.5.0 »).
  final Future<String>? version;

  final DashHomeHeaderBuilder? homeHeader;

  /// Mémorise la barre latérale réduite ; en mémoire seulement si `null`.
  final DashPrefs? prefs;

  @override
  State<DashShell> createState() => _DashShellState();
}

typedef _Dest = ({IconData icon, String label});

class _DashShellState extends State<DashShell> {
  static const _compactKey = 'sidebarCompact';

  int _index = 0; // 0 = accueil
  bool _fullscreen = false;
  late final _prefs = widget.prefs ?? DashPrefs();

  List<DashModule> get _modules => widget.modules.where((m) => m.isAvailable).toList();

  void _go(int i) => setState(() {
    _index = i;
    _fullscreen = false;
  });

  bool _onFullscreen(DashFullscreenNotification n) {
    setState(() => _fullscreen = n.fullscreen);
    return true;
  }

  bool _open(String id) {
    final i = _modules.indexWhere((m) => m.id == id);
    if (i < 0) return false;
    _go(i + 1);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final modules = _modules;
    final width = MediaQuery.sizeOf(context).width;
    final page = _index == 0
        ? _Home(
            title: widget.title,
            modules: modules,
            onOpen: (i) => _go(i + 1),
            header: widget.homeHeader?.call(context, _open),
          )
        // Clé globale : la page garde son état quand la navigation autour d'elle change.
        : KeyedSubtree(
            key: GlobalObjectKey(modules[_index - 1]),
            child: NotificationListener<DashFullscreenNotification>(
              onNotification: _onFullscreen,
              child: Builder(builder: modules[_index - 1].buildPage),
            ),
          );
    if (_fullscreen) return Scaffold(body: SafeArea(child: page));

    final List<_Dest> destinations = [
      (icon: Icons.home_outlined, label: 'Accueil'),
      for (final m in modules) (icon: m.icon, label: m.title),
    ];

    if (width >= 720) {
      final canExpand = width >= 1000;
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              title: widget.title,
              version: widget.version,
              compact: !canExpand || _prefs.flag(_compactKey),
              onToggle: canExpand ? () => setState(() => _prefs.setFlag(_compactKey, !_prefs.flag(_compactKey))) : null,
              destinations: destinations,
              selected: _index,
              onSelect: _go,
            ),
            Expanded(child: page),
          ],
        ),
      );
    }
    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: destinations.length < 2
          ? null
          : _BottomBar(destinations: destinations, selected: _index, onSelect: _go),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.title,
    required this.version,
    required this.compact,
    required this.onToggle,
    required this.destinations,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final Future<String>? version;
  final bool compact;

  /// Réduire ou agrandir ; `null` si la fenêtre est trop étroite pour la barre complète.
  final VoidCallback? onToggle;
  final List<_Dest> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: compact ? 88 : 240,
      color: DashTheme.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 0 : 20, 22, compact ? 0 : 16, 26),
              child: compact
                  ? const Center(child: DashLogo(size: 44))
                  : Row(
                      children: [
                        const DashLogo(size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: text.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
            ),
            for (final (i, d) in destinations.indexed)
              _SidebarItem(dest: d, selected: i == selected, compact: compact, onTap: () => onSelect(i)),
            const Spacer(),
            if (onToggle case final toggle?)
              _SidebarItem(
                key: const Key('sidebarToggle'),
                dest: compact
                    ? (icon: Icons.keyboard_double_arrow_right, label: 'Agrandir le menu')
                    : (icon: Icons.keyboard_double_arrow_left, label: 'Réduire le menu'),
                selected: false,
                compact: compact,
                onTap: toggle,
              ),
            if (version != null)
              FutureBuilder<String>(
                future: version,
                builder: (context, snap) => Padding(
                  padding: EdgeInsets.fromLTRB(compact ? 0 : 24, 8, 0, 20),
                  child: Text(
                    snap.data ?? '',
                    key: const Key('version'),
                    textAlign: compact ? TextAlign.center : TextAlign.start,
                    style: text.bodyMedium?.copyWith(color: Colors.white54),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    super.key,
    required this.dest,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final _Dest dest;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Colors.white.withValues(alpha: 0.82);
    final item = Material(
      color: selected ? DashTheme.green : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        hoverColor: Colors.white.withValues(alpha: 0.06),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 16, vertical: 13),
          child: Row(
            mainAxisAlignment: compact ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(dest.icon, color: fg, size: 24),
              if (!compact) ...[
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    dest.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: 16, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: compact ? Tooltip(message: dest.label, child: item) : item,
    );
  }
}

/// Barre du bas (mobile) : onglet actif en pastille verte pleine.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.destinations, required this.selected, required this.onSelect});

  final List<_Dest> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(
            children: [
              for (final (i, d) in destinations.indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Material(
                      color: i == selected ? DashTheme.green : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => onSelect(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(d.icon, color: i == selected ? Colors.white : theme.colorScheme.onSurfaceVariant),
                              const SizedBox(height: 4),
                              Text(
                                d.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: i == selected ? Colors.white : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({required this.title, required this.modules, required this.onOpen, this.header});

  final String title;
  final List<DashModule> modules;
  final void Function(int) onOpen;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 720;
    return ListView(
      padding: EdgeInsets.fromLTRB(narrow ? 16 : 36, narrow ? 24 : 28, narrow ? 16 : 32, 32),
      children: [
        if (narrow)
          Row(
            children: [
              const DashLogo(size: 52),
              const SizedBox(width: 14),
              Text(title, style: theme.textTheme.displaySmall?.copyWith(fontSize: 32)),
            ],
          )
        else
          Text('Accueil', style: theme.textTheme.displaySmall?.copyWith(fontSize: 44)),
        SizedBox(height: narrow ? 20 : 18),
        if (header != null) ...[header!, SizedBox(height: narrow ? 28 : 34)],
        Text('Outils', style: theme.textTheme.headlineMedium?.copyWith(fontSize: narrow ? 30 : 34)),
        const SizedBox(height: 18),
        if (narrow)
          for (final (i, m) in modules.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _ModuleRow(module: m, onTap: () => onOpen(i)),
            )
        else
          ResponsiveGrid(
            minColumnWidth: 300,
            maxColumns: 3,
            spacing: 18,
            children: [for (final (i, m) in modules.indexed) _ModuleCard(module: m, onTap: () => onOpen(i))],
          ),
      ],
    );
  }
}

/// Visuel d'un module : son illustration, ou son icône sur fond coloré.
class _ModuleArt extends StatelessWidget {
  const _ModuleArt({required this.module});

  final DashModule module;

  @override
  Widget build(BuildContext context) {
    final img = module.illustration;
    if (img != null) return Image(image: img, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    final accent = module.accent ?? DashTheme.green;
    return ColoredBox(
      color: accent.withValues(alpha: 0.14),
      child: Center(child: Icon(module.icon, color: accent, size: 56)),
    );
  }
}

/// Carte d'outil (grand écran) : illustration, titre, description, bouton.
class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.module, required this.onTap});

  final DashModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(aspectRatio: 1.57, child: _ModuleArt(module: module)),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(module.title, style: theme.textTheme.headlineSmall?.copyWith(fontSize: 26)),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 48,
                    child: Text(
                      module.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: onTap,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                      textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 17),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(module.actionLabel, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ligne d'outil (mobile) : vignette, titre, description courte, chevron.
class _ModuleRow extends StatelessWidget {
  const _ModuleRow({required this.module, required this.onTap});

  final DashModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(width: 120, height: 92, child: _ModuleArt(module: module)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(module.title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      module.shortDescription,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: DashTheme.green, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}
