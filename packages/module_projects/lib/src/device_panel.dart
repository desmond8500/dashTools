import 'dart:async';
import 'dart:convert';

import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:project_store/project_store.dart';
import 'package:web_ie/web_ie.dart';

import 'camera_registry.dart';
import 'device_edit_page.dart';
import 'projects_controller.dart';
import 'ui.dart';
import 'vault_dialogs.dart';

/// Fiche d'un appareil enregistré : caractéristiques, accès et actions.
class DevicePanel extends StatefulWidget {
  const DevicePanel({super.key, required this.controller, required this.device, this.onDeleted, this.showTitle = true});

  final ProjectsController controller;
  final SavedDevice device;
  final VoidCallback? onDeleted;
  final bool showTitle;

  @override
  State<DevicePanel> createState() => _DevicePanelState();
}

class _DevicePanelState extends State<DevicePanel> {
  /// Mot de passe affiché, avec le secret dont il vient.
  (Secret, String)? _revealed;

  ProjectsController get c => widget.controller;
  SavedDevice get d => widget.device;

  /// Mot de passe déchiffré, ou `null` si l'utilisateur annule.
  Future<String?> _password() async {
    if (!await ensureUnlocked(context, c)) return null;
    try {
      return await c.decrypt(d);
    } on Object {
      if (mounted) showSnack(context, 'Mot de passe illisible', error: true);
      return null;
    }
  }

  Future<void> _toggleReveal() async {
    if (_revealed != null) return setState(() => _revealed = null);
    final secret = d.password!;
    final p = await _password();
    if (p != null && mounted) setState(() => _revealed = (secret, p));
  }

  Future<void> _copyPassword() async {
    final p = await _password();
    if (p == null) return;
    await Clipboard.setData(ClipboardData(text: p));
    if (mounted) showSnack(context, 'Mot de passe copié, effacé du presse-papiers dans 30 s');
    Timer(const Duration(seconds: 30), () async {
      if ((await Clipboard.getData(Clipboard.kTextPlain))?.text == p) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    });
  }

  Future<void> _copy(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) showSnack(context, '$label : copié');
  }

  Future<void> _configure() async {
    String? password;
    if (d.password != null) {
      password = await _password();
      if (password == null) return;
    }
    if (!mounted) return;
    final cam = cameraFromDevice(d);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CameraDetailPage(
          camera: cam,
          registry: ProjectCameraRegistry(c),
          web: c.web,
          username: d.username.isEmpty ? null : d.username,
          password: password,
          protocol: ManagementProtocol.values.where((p) => p.name == d.protocol).firstOrNull,
        ),
      ),
    );
    await _refreshFrom(cam);
  }

  /// Reporte dans la fiche ce qui a été lu ou changé sur la caméra (nouvelle IP, firmware...).
  Future<void> _refreshFrom(DiscoveredCamera cam) async {
    final saved = c.device(d.id);
    if (saved == null) return;
    final fresh = deviceFromCamera(cam, projectId: saved.projectId, name: saved.name, existing: saved);
    if (jsonEncode(fresh.toJson()) == jsonEncode(saved.toJson())) return;
    try {
      await c.saveDevices([fresh]);
      if (mounted) showSnack(context, 'Fiche mise à jour depuis la caméra');
    } on Object catch (e) {
      if (mounted) showSnack(context, 'Fiche non mise à jour : $e', error: true);
    }
  }

  Future<void> _openWeb(WebOpener web) async {
    final url = IeBrowser.deviceAddress(d.ip, httpPort: d.httpPort, httpsPort: d.httpsPort);
    if (url == null) return showSnack(context, 'Adresse IP invalide', error: true);
    try {
      await web.open(url, name: d.name);
    } on IeBrowserException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  Future<void> _edit() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DeviceEditPage(controller: c, device: d),
    ),
  );

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Supprimer « ${d.name} » ?',
      text: 'Sa fiche et son mot de passe enregistré seront effacés. L\'appareil lui-même n\'est pas modifié.',
      action: 'Supprimer',
      danger: true,
    );
    if (!ok) return;
    try {
      await c.deleteDevice(d.id);
      widget.onDeleted?.call();
    } on Object catch (e) {
      if (mounted) showSnack(context, 'Suppression impossible : $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ports = [
      if (d.httpPort != null) 'HTTP ${d.httpPort}',
      if (d.httpsPort != null) 'HTTPS ${d.httpsPort}',
      if (d.sdkPort != null) 'SDK ${d.sdkPort}',
      if (d.rtspPort != null) 'RTSP ${d.rtspPort}',
    ].join(', ');
    // Masqué dès que le coffre se verrouille ou que le mot de passe change.
    final revealed = c.unlocked && identical(_revealed?.$1, d.password) ? _revealed?.$2 : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showTitle) ...[
          Text(d.name, style: theme.textTheme.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
        ],
        Text(
          [d.kind.label, c.path(d.projectId)].join(' · '),
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _title(context, 'Accès'),
              _row(context, 'Utilisateur', d.username),
              if (d.password == null)
                _row(context, 'Mot de passe', 'Non enregistré', copy: false)
              else
                _line(
                  context,
                  'Mot de passe',
                  revealed == null
                      ? const Text('••••••••', key: Key('hiddenPassword'))
                      : SelectableText(revealed, key: const Key('password')),
                  [
                    IconButton(
                      key: const Key('reveal'),
                      tooltip: revealed == null ? 'Afficher' : 'Masquer',
                      visualDensity: VisualDensity.compact,
                      onPressed: revealed == null && _revealed != null
                          ? () {
                              _revealed = null;
                              _toggleReveal();
                            }
                          : _toggleReveal,
                      icon: Icon(revealed == null ? Icons.visibility : Icons.visibility_off, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Copier',
                      visualDensity: VisualDensity.compact,
                      onPressed: _copyPassword,
                      icon: const Icon(Icons.copy, size: 18),
                    ),
                  ],
                ),
              const SizedBox(height: 16),
              _title(context, 'Réseau'),
              _row(context, 'Adresse IP', d.ip),
              _row(context, 'Masque', d.subnetMask),
              _row(context, 'Passerelle', d.gateway),
              if (d.dhcp) _row(context, 'DHCP', 'Activé', copy: false),
              _row(context, 'MAC', d.mac),
              _row(context, 'Ports', ports, copy: false),
              const SizedBox(height: 16),
              _title(context, 'Caractéristiques'),
              _row(context, 'Marque', d.brand, copy: false),
              _row(context, 'Modèle', d.model),
              _row(context, 'N° de série', d.serialNumber),
              _row(context, 'Firmware', d.firmware),
              _row(context, 'Emplacement', d.location, copy: false),
              for (final e in d.extras.entries) _row(context, e.key, e.value),
              if (d.notes.isNotEmpty) ...[
                const SizedBox(height: 16),
                _title(context, 'Notes'),
                SelectableText(d.notes),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 10,
          runSpacing: 10,
          children: [
            TextButton.icon(
              key: const Key('deviceDelete'),
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Supprimer'),
            ),
            OutlinedButton.icon(
              key: const Key('deviceEdit'),
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Modifier'),
            ),
            if (c.web case final web? when d.ip.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('deviceWeb'),
                onPressed: () => _openWeb(web),
                icon: const Icon(Icons.language),
                label: const Text('Interface web (IE)'),
              ),
            if (d.kind == DeviceKind.camera && d.ip.isNotEmpty)
              FilledButton.icon(
                key: const Key('deviceConfigure'),
                onPressed: _configure,
                icon: const Icon(Icons.tune),
                label: const Text('Configurer'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
  );

  /// Rien si la valeur est inconnue.
  Widget _row(BuildContext context, String label, String value, {bool copy = true}) => value.isEmpty
      ? const SizedBox.shrink()
      : _line(context, label, SelectableText(value), [
          if (copy)
            IconButton(
              tooltip: 'Copier',
              visualDensity: VisualDensity.compact,
              onPressed: () => _copy(label, value),
              icon: const Icon(Icons.copy, size: 18),
            ),
        ]);

  Widget _line(BuildContext context, String label, Widget value, List<Widget> actions) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 40),
    child: Row(
      children: [
        SizedBox(
          width: 116,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
        Expanded(child: value),
        ...actions,
      ],
    ),
  );
}

/// Fiche en plein écran (fenêtre étroite, mobile).
class DevicePage extends StatelessWidget {
  const DevicePage({super.key, required this.controller, required this.deviceId});

  final ProjectsController controller;
  final String deviceId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final d = controller.device(deviceId);
      return Scaffold(
        appBar: AppBar(title: Text(d?.name ?? '')),
        body: d == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: DashContentWidth(
                    maxWidth: 720,
                    child: DashPanel(
                      child: DevicePanel(
                        controller: controller,
                        device: d,
                        showTitle: false,
                        onDeleted: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                ),
              ),
      );
    },
  );
}

/// Panneau blanc à coins arrondis (colonnes de la page).
class DashPanel extends StatelessWidget {
  const DashPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}
