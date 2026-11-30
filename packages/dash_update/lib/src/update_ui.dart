import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'update_controller.dart';

/// Ouvre une URL dans le navigateur du système (desktop).
Future<void> openInBrowser(Uri uri) async {
  final url = uri.toString();
  try {
    if (Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [url]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [url]);
    }
  } on ProcessException {
    // Pas de navigateur : l'adresse reste affichée et sélectionnable.
  }
}

/// Affiche une bannière au-dessus de [child] quand une nouvelle version est publiée.
///
/// La vérification est lancée [startDelay] après le démarrage.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({
    super.key,
    required this.controller,
    required this.child,
    this.checkOnStart = true,
    this.startDelay = const Duration(seconds: 3),
  });

  final UpdateController controller;
  final Widget child;
  final bool checkOnStart;
  final Duration startDelay;

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.checkOnStart) _timer = Timer(widget.startDelay, widget.controller.check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final show = c.updateAvailable && !c.dismissed && c.status != UpdateStatus.checking;
      return Material(
        child: Column(
          children: [
            if (show)
              SafeArea(
                bottom: false,
                child: MaterialBanner(
                  leading: const Icon(Icons.system_update),
                  content: Text('DashTools ${c.latest!.version} est disponible (version actuelle : ${c.current}).'),
                  actions: [
                    TextButton(onPressed: c.dismiss, child: const Text('Plus tard')),
                    FilledButton(
                      onPressed: () => showUpdateDialog(context, c),
                      child: Text(c.canInstall ? 'Mettre à jour' : 'Voir'),
                    ),
                  ],
                ),
              ),
            Expanded(child: widget.child),
          ],
        ),
      );
    },
  );
}

/// Fenêtre de détail de la mise à jour (notes + installation).
Future<void> showUpdateDialog(BuildContext context, UpdateController controller) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Mise à jour de DashTools'),
    content: SizedBox(width: 520, child: UpdatePanel(controller: controller, compact: true)),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
  ),
);

/// Version installée, état de la vérification, notes de version et actions.
class UpdatePanel extends StatelessWidget {
  const UpdatePanel({super.key, required this.controller, this.compact = false});

  final UpdateController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final theme = Theme.of(context);
      final latest = c.latest;
      final status = switch (c.status) {
        UpdateStatus.idle => 'Aucune vérification pour le moment.',
        UpdateStatus.checking => 'Recherche de mises à jour…',
        UpdateStatus.upToDate => 'DashTools est à jour.',
        UpdateStatus.available => 'Nouvelle version disponible : ${latest?.version}.',
        UpdateStatus.downloading => 'Téléchargement de la version ${latest?.version}…',
        UpdateStatus.installing => 'Installation : DashTools va se fermer puis redémarrer.',
        UpdateStatus.error => c.error ?? 'Erreur',
      };
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Version installée : ${c.current ?? '…'}', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(status, style: c.status == UpdateStatus.error ? TextStyle(color: theme.colorScheme.error) : null),
          if (c.status == UpdateStatus.downloading || c.status == UpdateStatus.installing) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: c.status == UpdateStatus.installing ? null : c.progress),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (c.updateAvailable && c.canInstall)
                FilledButton.icon(
                  onPressed: c.busy ? null : c.install,
                  icon: const Icon(Icons.download),
                  label: Text('Installer la version ${latest!.version}'),
                ),
              OutlinedButton.icon(
                onPressed: c.busy ? null : c.check,
                icon: const Icon(Icons.refresh),
                label: const Text('Rechercher des mises à jour'),
              ),
              if (latest != null)
                TextButton.icon(
                  onPressed: () => openInBrowser(c.updateAvailable ? latest.pageUrl : c.checker.releasesPage),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(c.updateAvailable && !c.canInstall ? 'Télécharger' : 'Page des versions'),
                ),
            ],
          ),
          if (c.updateAvailable && !c.canInstall) ...[
            const SizedBox(height: 8),
            SelectableText(latest!.pageUrl.toString(), style: theme.textTheme.bodySmall),
          ],
          if (latest != null && latest.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Notes de ${latest.name}', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: compact ? 240 : double.infinity),
              child: SingleChildScrollView(
                primary: false,
                child: SelectableText(latest.notes.trim(), style: theme.textTheme.bodySmall),
              ),
            ),
          ],
        ],
      );
    },
  );
}
