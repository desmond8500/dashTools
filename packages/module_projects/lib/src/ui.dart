import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:project_store/project_store.dart';

import 'projects_controller.dart';

void showSnack(BuildContext context, String msg, {bool error = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? Theme.of(context).colorScheme.error : null));
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 420, child: Text(text)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            key: const Key('confirm'),
            style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

IconData deviceIcon(DeviceKind k) => switch (k) {
  DeviceKind.camera => Icons.videocam_outlined,
  DeviceKind.recorder => Icons.dvr_outlined,
  DeviceKind.accessControl => Icons.meeting_room_outlined,
  DeviceKind.alarm => Icons.notifications_active_outlined,
  DeviceKind.networkSwitch => Icons.lan_outlined,
  DeviceKind.router => Icons.router_outlined,
  DeviceKind.accessPoint => Icons.wifi,
  DeviceKind.computer => Icons.computer_outlined,
  DeviceKind.other => Icons.devices_other_outlined,
};

/// Champ avec libellé au-dessus (style des maquettes), œil pour les mots de passe.
class LabeledField extends StatefulWidget {
  const LabeledField(
    this.label,
    this.controller, {
    super.key,
    this.password = false,
    this.autofocus = false,
    this.enabled = true,
    this.hint,
    this.helper,
    this.maxLines = 1,
    this.keyboardType,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final bool password;
  final bool autofocus;
  final bool enabled;
  final String? hint;
  final String? helper;
  final int maxLines;
  final TextInputType? keyboardType;
  final VoidCallback? onSubmitted;

  @override
  State<LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<LabeledField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => Labeled(
    widget.label,
    child: TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: widget.password && _obscure,
      autocorrect: !widget.password,
      enableSuggestions: !widget.password,
      maxLines: widget.maxLines,
      keyboardType: widget.keyboardType,
      onSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 2,
        suffixIcon: widget.password
            ? IconButton(
                tooltip: _obscure ? 'Afficher' : 'Masquer',
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              )
            : null,
      ),
    ),
  );
}

class Labeled extends StatelessWidget {
  const Labeled(this.label, {super.key, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// Choix d'un projet dans l'arborescence.
class ProjectPicker extends StatelessWidget {
  const ProjectPicker({
    super.key,
    required this.controller,
    required this.value,
    required this.onChanged,
    this.label = 'Projet',
    this.rootLabel,
    this.exclude = const {},
  });

  final ProjectsController controller;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;

  /// Propose aussi « aucun parent » sous ce libellé.
  final String? rootLabel;
  final Set<String> exclude;

  @override
  Widget build(BuildContext context) {
    final tree = [
      for (final (p, depth) in controller.tree())
        if (!exclude.contains(p.id)) (p, depth),
    ];
    return Labeled(
      label,
      child: DropdownButtonFormField<String?>(
        // Recrée le champ quand le choix vient d'ailleurs (nouveau projet).
        key: ValueKey('$value/${tree.length}'),
        initialValue: value,
        isExpanded: true,
        decoration: const InputDecoration(isDense: true),
        hint: const Text('Choisir un projet'),
        selectedItemBuilder: (_) => [
          if (rootLabel != null) Text(rootLabel!, overflow: TextOverflow.ellipsis),
          for (final (p, _) in tree) Text(controller.path(p.id), overflow: TextOverflow.ellipsis),
        ],
        items: [
          if (rootLabel != null) DropdownMenuItem(value: null, child: Text(rootLabel!)),
          for (final (p, depth) in tree)
            DropdownMenuItem(
              value: p.id,
              child: Padding(
                padding: EdgeInsets.only(left: 20.0 * depth),
                child: Text(p.name, overflow: TextOverflow.ellipsis),
              ),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Ligne à icône (sous-projet, appareil), même style que les caméras détectées.
class ItemTile extends StatelessWidget {
  const ItemTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.selected = false,
    this.trailing,
    this.color = DashTheme.green,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? DashTheme.green.withValues(alpha: 0.10) : theme.colorScheme.surfaceContainerLowest,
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
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                ?trailing,
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
