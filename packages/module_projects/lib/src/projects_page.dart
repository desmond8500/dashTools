import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:project_store/project_store.dart';

import 'device_edit_page.dart';
import 'device_panel.dart';
import 'project_dialog.dart';
import 'projects_controller.dart';
import 'ui.dart';
import 'vault_dialogs.dart';

const _projectColor = Color(0xFFF97316);

/// Page Projets : arborescence, contenu du projet et fiche de l'appareil.
///
/// Grand écran : trois colonnes. Écran moyen : arborescence + contenu, la fiche
/// s'ouvre en plein écran. Mobile : l'arborescence, puis le projet choisi.
class ProjectsPage extends StatefulWidget {
  const ProjectsPage({super.key, required this.controller});
  final ProjectsController controller;

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  final _search = TextEditingController();
  String? _deviceId;

  ProjectsController get c => widget.controller;
  String get _query => _search.text.trim();

  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _deleteProject(Project p) async {
    final subs = c.subtree(p.id).length - 1;
    final devices = c.countIn(p.id);
    final content = [
      if (subs > 0) '$subs sous-projet${subs > 1 ? 's' : ''}',
      if (devices > 0) '$devices appareil${devices > 1 ? 's' : ''} avec leurs mots de passe',
    ].join(' et ');
    final ok = await confirmDialog(
      context,
      title: 'Supprimer « ${p.name} » ?',
      text: content.isEmpty ? 'Ce projet est vide.' : 'Seront aussi supprimés : $content. C\'est définitif.',
      action: 'Supprimer',
      danger: true,
    );
    if (!ok) return;
    try {
      await c.deleteProject(p.id);
    } on Object catch (e) {
      if (mounted) showSnack(context, 'Suppression impossible : $e', error: true);
    }
  }

  Future<void> _newProject({String? parentId}) async {
    final id = await editProject(context, c, parentId: parentId);
    if (id == null) return;
    if (parentId != null) c.collapsed.remove(parentId);
    _search.clear();
    c.select(id);
  }

  Future<void> _newDevice(Project p, {required bool inline}) async {
    final id = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => DeviceEditPage(controller: c, projectId: p.id),
      ),
    );
    if (id != null && mounted && inline) setState(() => _deviceId = id);
  }

  void _openDevice(SavedDevice d, {required bool inline}) {
    if (inline) return setState(() => _deviceId = d.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DevicePage(controller: c, deviceId: d.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 700;
        final inside = narrow && c.selected != null && _query.isEmpty;
        return PopScope(
          canPop: !inside,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) c.select(null);
          },
          child: Scaffold(
            appBar: AppBar(
              leading: inside
                  ? BackButton(key: const Key('projectBack'), onPressed: () => c.select(c.selected?.parentId))
                  : null,
              title: Text(inside ? c.selected!.name : 'Projets'),
              actions: [_vaultButton(context), const SizedBox(width: 12)],
            ),
            body: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: _body(context, box, inside)),
          ),
        );
      },
    ),
  );

  Widget _body(BuildContext context, BoxConstraints box, bool inside) {
    if (c.error != null) return DashPanel(child: _LoadError(controller: c));
    if (!c.loaded) return const Center(child: CircularProgressIndicator());
    if (box.maxWidth < 700) {
      return DashPanel(
        child: inside
            ? _content(context, inline: false, title: false)
            : _query.isNotEmpty
            ? Column(
                children: [
                  _searchField(),
                  const SizedBox(height: 14),
                  Expanded(child: _content(context, inline: false)),
                ],
              )
            : _treePanel(context),
      );
    }
    final wide = box.maxWidth >= 1000;
    final device = c.device(_deviceId);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: box.maxWidth >= 1300 ? 320 : 280,
          child: DashPanel(child: _treePanel(context)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DashPanel(child: _content(context, inline: wide)),
        ),
        if (wide) ...[
          const SizedBox(width: 12),
          Expanded(
            child: DashPanel(
              child: device == null
                  ? const _Empty(icon: Icons.devices_other_outlined, text: 'Sélectionnez un appareil dans la liste.')
                  : DevicePanel(key: ValueKey(device.id), controller: c, device: device),
            ),
          ),
        ],
      ],
    );
  }

  Widget _vaultButton(BuildContext context) {
    if (!c.loaded || !c.hasVault) return const SizedBox.shrink();
    return PopupMenuButton<VoidCallback>(
      key: const Key('vault'),
      tooltip: c.unlocked ? 'Mots de passe déverrouillés' : 'Mots de passe verrouillés',
      icon: Icon(c.unlocked ? Icons.lock_open : Icons.lock_outline, color: c.unlocked ? DashTheme.green : null),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        c.unlocked
            ? PopupMenuItem(value: c.lock, child: const Text('Verrouiller les mots de passe'))
            : PopupMenuItem(
                value: () => ensureUnlocked(context, c),
                child: const Text('Déverrouiller les mots de passe'),
              ),
        PopupMenuItem(
          value: () => changeMasterPassword(context, c),
          child: const Text('Changer le mot de passe maître'),
        ),
      ],
    );
  }

  Widget _searchField() => TextField(
    key: const Key('projectSearch'),
    controller: _search,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(
      isDense: true,
      hintText: 'Chercher un appareil',
      prefixIcon: const Icon(Icons.search),
      suffixIcon: _query.isEmpty
          ? null
          : IconButton(tooltip: 'Effacer', onPressed: () => setState(_search.clear), icon: const Icon(Icons.close)),
    ),
  );

  Widget _treePanel(BuildContext context) {
    final tree = c.tree(hiddenChildrenOf: c.collapsed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _searchField(),
        const SizedBox(height: 14),
        Expanded(
          child: tree.isEmpty
              ? const _Empty(
                  icon: Icons.folder_outlined,
                  text: 'Créez un projet par site ou par client, puis rangez-y vos appareils.',
                )
              : ListView(
                  padding: EdgeInsets.zero,
                  children: [for (final (p, depth) in tree) _treeRow(context, p, depth)],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            key: const Key('addProject'),
            onPressed: _newProject,
            icon: const Icon(Icons.add),
            label: const Text('Nouveau projet'),
          ),
        ),
      ],
    );
  }

  Widget _treeRow(BuildContext context, Project p, int depth) {
    final theme = Theme.of(context);
    final selected = p.id == c.selectedId && _query.isEmpty;
    final hasChildren = c.children(p.id).isNotEmpty;
    return Material(
      key: Key('project-${p.id}'),
      color: selected ? DashTheme.green.withValues(alpha: 0.10) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          setState(_search.clear);
          c.select(p.id);
        },
        child: Padding(
          // Décalage plafonné pour rester lisible dans les arborescences profondes.
          padding: EdgeInsets.only(left: 16.0 * depth.clamp(0, 6)),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                height: 44,
                child: hasChildren
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: c.collapsed.contains(p.id) ? 'Déplier' : 'Replier',
                        onPressed: () => c.toggle(p.id),
                        icon: Icon(c.collapsed.contains(p.id) ? Icons.chevron_right : Icons.expand_more, size: 20),
                      )
                    : null,
              ),
              const Icon(Icons.folder_outlined, color: _projectColor, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${c.countIn(p.id)}',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              SizedBox(width: 34, child: _projectMenu(p)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _projectMenu(Project p) => PopupMenuButton<VoidCallback>(
    key: Key('projectMenu-${p.id}'),
    tooltip: 'Actions du projet',
    padding: EdgeInsets.zero,
    icon: const Icon(Icons.more_vert, size: 20),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: () => _newProject(parentId: p.id),
        child: const Text('Ajouter un sous-projet'),
      ),
      PopupMenuItem(
        value: () => editProject(context, c, project: p),
        child: const Text('Modifier ou déplacer'),
      ),
      PopupMenuItem(value: () => _deleteProject(p), child: const Text('Supprimer')),
    ],
  );

  /// Contenu du projet choisi, ou résultats de la recherche.
  Widget _content(BuildContext context, {required bool inline, bool title = true}) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (_query.isNotEmpty) {
      final found = c.search(_query);
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          Text('Résultats', style: theme.textTheme.titleLarge),
          const SizedBox(height: 14),
          if (found.isEmpty) Text('Aucun appareil ne correspond à « $_query ».', style: muted),
          for (final d in found) _deviceTile(d, inline: inline, subtitle: [d.ip, c.path(d.projectId)]),
        ],
      );
    }
    final p = c.selected;
    if (p == null) {
      return const _Empty(icon: Icons.folder_open_outlined, text: 'Sélectionnez un projet dans la liste.');
    }
    final children = c.children(p.id);
    final devices = c.devicesIn(p.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (p.parentId != null && c.project(p.parentId) != null) Text(c.path(p.parentId!), style: muted),
              if (title) Text(p.name, style: theme.textTheme.titleLarge),
              if (p.notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SelectableText(p.notes, style: muted),
                ),
              const SizedBox(height: 14),
              for (final s in children)
                ItemTile(
                  icon: Icons.folder_outlined,
                  color: _projectColor,
                  title: s.name,
                  subtitle: '${c.countIn(s.id)} appareil${c.countIn(s.id) > 1 ? 's' : ''}',
                  onTap: () => c.select(s.id),
                ),
              for (final d in devices) _deviceTile(d, inline: inline, subtitle: [d.ip, d.brand, d.model, d.location]),
              if (children.isEmpty && devices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Aucun appareil. Ajoutez-en un ici, ou enregistrez une caméra trouvée depuis la page Caméras.',
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              key: const Key('addSubproject'),
              onPressed: () => _newProject(parentId: p.id),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Sous-projet'),
            ),
            OutlinedButton.icon(
              key: const Key('addDevice'),
              onPressed: () => _newDevice(p, inline: inline),
              icon: const Icon(Icons.add),
              label: const Text('Appareil'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _deviceTile(SavedDevice d, {required bool inline, required List<String> subtitle}) => ItemTile(
    key: Key('device-${d.id}'),
    icon: deviceIcon(d.kind),
    title: d.name,
    subtitle: subtitle.where((s) => s.isNotEmpty).join(' · '),
    selected: inline && d.id == _deviceId,
    trailing: d.password == null
        ? null
        : Tooltip(
            message: 'Mot de passe enregistré',
            child: Icon(Icons.key_outlined, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
    onTap: () => _openDevice(d, inline: inline),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.controller});
  final ProjectsController controller;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline, size: 44, color: Theme.of(context).colorScheme.error),
        const SizedBox(height: 12),
        SelectableText(controller.error!, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        const Text('Rien n\'a été modifié. Restaurez ce fichier, puis réessayez.', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: controller.load, child: const Text('Réessayer')),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
