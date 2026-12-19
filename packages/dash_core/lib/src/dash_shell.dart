import 'package:material_ui/material_ui.dart';

import 'dash_logo.dart';
import 'dash_module.dart';
import 'dash_theme.dart';
import 'responsive_grid.dart';

/// Coquille de l'application : accueil + navigation entre modules.
///
/// Écran large (desktop, tablette) : barre latérale sombre avec le logo.
/// Écran étroit (mobile) : barre de navigation en bas.
class DashShell extends StatefulWidget {
  const DashShell({super.key, required this.title, required this.modules, this.subtitle = 'Boîte à outils Dash'});

  final String title;
  final String subtitle;
  final List<DashModule> modules;

  @override
  State<DashShell> createState() => _DashShellState();
}

typedef _Dest = ({IconData icon, String label, Color? accent});

class _DashShellState extends State<DashShell> {
  int _index = 0; // 0 = accueil

  List<DashModule> get _modules => widget.modules.where((m) => m.isAvailable).toList();

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final modules = _modules;
    final width = MediaQuery.sizeOf(context).width;
    final page = _index == 0
        ? _Home(title: widget.title, subtitle: widget.subtitle, modules: modules, onOpen: (i) => _go(i + 1))
        : KeyedSubtree(key: ValueKey(modules[_index - 1].id), child: modules[_index - 1].buildPage(context));

    final List<_Dest> destinations = [
      (icon: Icons.space_dashboard_outlined, label: 'Accueil', accent: null),
      for (final m in modules) (icon: m.icon, label: m.title, accent: m.accent),
    ];

    if (width >= 720) {
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              title: widget.title,
              subtitle: widget.subtitle,
              compact: width < 1000,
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
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: _go,
              destinations: [for (final d in destinations) NavigationDestination(icon: Icon(d.icon), label: d.label)],
            ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.title,
    required this.subtitle,
    required this.compact,
    required this.destinations,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final String subtitle;
  final bool compact;
  final List<_Dest> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: compact ? 84 : 248,
      color: DashTheme.navy,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 0 : 20, 24, compact ? 0 : 16, 28),
              child: compact
                  ? const Center(child: DashLogo(size: 40))
                  : Row(
                      children: [
                        const DashLogo(size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: text.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                              Text(subtitle, style: text.bodySmall?.copyWith(color: Colors.white60)),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'NAVIGATION',
                  style: text.labelSmall?.copyWith(
                    color: Colors.white38,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            for (final (i, d) in destinations.indexed)
              _SidebarItem(dest: d, selected: i == selected, compact: compact, onTap: () => onSelect(i)),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.dest, required this.selected, required this.compact, required this.onTap});

  final _Dest dest;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = dest.accent ?? DashTheme.cyan;
    final fg = selected ? Colors.white : Colors.white70;
    final item = Material(
      color: selected ? Colors.white.withValues(alpha: 0.10) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12, vertical: 11),
          child: Row(
            mainAxisAlignment: compact ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(dest.icon, color: selected ? accent : fg, size: 22),
              if (!compact) ...[
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    dest.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontWeight: selected ? FontWeight.w600 : FontWeight.w500),
                  ),
                ),
                if (selected)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 12, vertical: 2),
      child: compact ? Tooltip(message: dest.label, child: item) : item,
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({required this.title, required this.subtitle, required this.modules, required this.onOpen});

  final String title;
  final String subtitle;
  final List<DashModule> modules;
  final void Function(int) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return ListView(
      padding: EdgeInsets.all(narrow ? 16 : 32),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(DashTheme.radius + 4),
          child: ColoredBox(
            color: DashTheme.brandBlue,
            child: Stack(
              children: [
                // Formes décoratives reprenant le cyan et l'ambre de l'icône.
                Positioned(
                  right: -60,
                  top: -80,
                  child: _Blob(size: 260, color: DashTheme.cyan.withValues(alpha: 0.35)),
                ),
                Positioned(
                  right: 120,
                  bottom: -90,
                  child: _Blob(size: 180, color: const Color(0xFF1E3A8A).withValues(alpha: 0.6)),
                ),
                Positioned(right: 70, top: 26, child: _Blob(size: 14, color: DashTheme.amber)),
                Padding(
                  padding: EdgeInsets.all(narrow ? 20 : 28),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(narrow ? 14 : 20),
                          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))],
                        ),
                        child: DashLogo(size: narrow ? 52 : 72),
                      ),
                      SizedBox(width: narrow ? 16 : 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: (narrow ? theme.textTheme.headlineSmall : theme.textTheme.headlineMedium)
                                  ?.copyWith(color: Colors.white),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$subtitle · ${modules.length} outil${modules.length > 1 ? 's' : ''} disponible${modules.length > 1 ? 's' : ''}',
                              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text('Outils', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Choisissez un outil pour commencer.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        ResponsiveGrid(
          minColumnWidth: 280,
          children: [for (final (i, m) in modules.indexed) _ModuleTile(module: m, onTap: () => onOpen(i))],
        ),
      ],
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module, required this.onTap});

  final DashModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = module.accent ?? theme.colorScheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(module.icon, color: accent, size: 26),
                  ),
                  const Spacer(),
                  Icon(Icons.arrow_forward, size: 20, color: theme.colorScheme.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 16),
              Text(module.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                module.description,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
