import 'package:material_ui/material_ui.dart';
import 'package:net_config/net_config.dart';

import 'network_controller.dart';

/// Confirmation, application et compte rendu d'une configuration sur une carte.
///
/// Retourne vrai si la configuration a été appliquée.
Future<bool> confirmAndApply(
  BuildContext context,
  NetworkController controller,
  NetAdapter adapter,
  IpSettings settings, {
  String? profileName,
}) async {
  final problems = settings.validate();
  if (problems.isNotEmpty) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Configuration invalide'),
        content: Text(problems.map((p) => '• $p').join('\n')),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
    return false;
  }
  final theme = Theme.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(profileName == null ? 'Appliquer sur ${adapter.name} ?' : 'Appliquer « $profileName » ?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Carte : ${adapter.name}', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text('Actuel : ${adapter.settings.summary}', style: theme.textTheme.bodySmall),
            Text('Nouveau : ${settings.summary}', style: theme.textTheme.bodyMedium),
            if (adapter.connected) ...[
              const SizedBox(height: 12),
              Text(
                'La connexion de cette carte sera coupée quelques secondes. Si vous êtes connecté à distance '
                'par cette carte, vous pouvez perdre l\'accès au PC.',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
              ),
            ],
            if (controller.elevated == false && controller.backend?.elevationHint != null) ...[
              const SizedBox(height: 12),
              Text(controller.backend!.elevationHint, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(
          key: const Key('confirmApply'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Appliquer'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await controller.apply(adapter, settings);
    messenger.showSnackBar(SnackBar(content: Text('${adapter.name} : ${settings.summary}')));
    return true;
  } on NetConfigException catch (e) {
    if (!context.mounted) return false;
    if (e.cancelled) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return false;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Échec de la modification'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e.message),
              if (e.details != null && e.details!.isNotEmpty) ...[
                const SizedBox(height: 12),
                SelectableText(e.details!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ],
            ],
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
      ),
    );
    return false;
  }
}

/// Choix de la carte sur laquelle appliquer un profil.
Future<NetAdapter?> pickAdapter(BuildContext context, NetworkController c, NetProfile p) {
  final candidates = c.adapters.where((a) => a.configurable).toList();
  return showDialog<NetAdapter>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text('Appliquer « ${p.name} » sur...'),
      children: [
        if (candidates.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Aucune carte configurable')),
        for (final a in candidates)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, a),
            child: ListTile(
              leading: Icon(adapterIcon(a)),
              title: Text(a.name),
              subtitle: Text(a.settings.summary),
              trailing: a.name == p.adapterName ? const Chip(label: Text('Préférée')) : null,
            ),
          ),
      ],
    ),
  );
}

IconData adapterIcon(NetAdapter a) => switch (a.kind) {
  AdapterKind.wifi => a.connected ? Icons.wifi : Icons.wifi_off,
  AdapterKind.ethernet => Icons.settings_ethernet,
  AdapterKind.other => Icons.lan_outlined,
};
