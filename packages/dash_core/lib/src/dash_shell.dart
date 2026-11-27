import 'package:material_ui/material_ui.dart';

import 'dash_module.dart';
import 'responsive_grid.dart';

/// Coquille de l'application : accueil + navigation entre modules.
///
/// Écran large (desktop, tablette) : barre latérale. Écran étroit (mobile) :
/// barre de navigation en bas.
class DashShell extends StatefulWidget {
  const DashShell({super.key, required this.title, required this.modules});

  final String title;
  final List<DashModule> modules;

  @override
  State<DashShell> createState() => _DashShellState();
}

class _DashShellState extends State<DashShell> {
  int _index = 0; // 0 = accueil

  List<DashModule> get _modules => widget.modules.where((m) => m.isAvailable).toList();

  @override
  Widget build(BuildContext context) {
    final modules = _modules;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final page = _index == 0
        ? _Home(modules: modules, onOpen: (i) => setState(() => _index = i + 1))
        : KeyedSubtree(key: ValueKey(modules[_index - 1].id), child: modules[_index - 1].buildPage(context));

    final destinations = [(Icons.home_outlined, 'Accueil'), for (final m in modules) (m.icon, m.title)];

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
              ),
              destinations: [
                for (final (icon, label) in destinations)
                  NavigationRailDestination(icon: Icon(icon), label: Text(label)),
              ],
            ),
            const VerticalDivider(width: 1),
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
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final (icon, label) in destinations) NavigationDestination(icon: Icon(icon), label: label),
              ],
            ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({required this.modules, required this.onOpen});

  final List<DashModule> modules;
  final void Function(int) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Outils', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 12),
        ResponsiveGrid(
          minColumnWidth: 300,
          children: [
            for (final (i, m) in modules.indexed)
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onOpen(i),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(m.icon, size: 36, color: theme.colorScheme.primary),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.title, style: theme.textTheme.titleMedium),
                              const SizedBox(height: 4),
                              Text(m.description, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
