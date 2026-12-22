import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:project_store/project_store.dart';

import 'project_dialog.dart';
import 'projects_controller.dart';
import 'ui.dart';
import 'vault_dialogs.dart';

/// Relie le module Caméras aux projets.
class ProjectCameraRegistry implements CameraRegistry {
  ProjectCameraRegistry(this.controller);

  final ProjectsController controller;

  @override
  Future<void> load() => controller.load();

  @override
  Listenable get changes => controller;

  @override
  String? savedName(DiscoveredCamera camera) {
    // Jamais par IP : la même adresse existe souvent sur plusieurs sites.
    final name = controller.devices
        .where((d) => d.sameDeviceAs(mac: camera.mac ?? '', serialNumber: camera.serialNumber ?? ''))
        .firstOrNull
        ?.name
        .trim();
    return name == null || name.isEmpty ? null : name;
  }

  @override
  Future<void> save(
    BuildContext context,
    List<DiscoveredCamera> cameras, {
    String username = '',
    String password = '',
    ManagementProtocol? protocol,
  }) async {
    await controller.load();
    if (!context.mounted) return;
    if (!controller.loaded) return showSnack(context, controller.error ?? 'Projets indisponibles', error: true);
    final message = await showDialog<String>(
      context: context,
      builder: (_) => _SaveDialog(
        controller: controller,
        cameras: cameras,
        username: username,
        password: password,
        protocol: protocol,
      ),
    );
    if (message != null && context.mounted) showSnack(context, message);
  }

  @override
  Future<void> passwordChanged(BuildContext context, DiscoveredCamera camera, String username, String password) async {
    await controller.load();
    // Pas de comparaison par IP : la même adresse existe souvent sur plusieurs sites.
    final matches = [
      for (final d in controller.devices)
        if (d.sameDeviceAs(mac: camera.mac ?? '', serialNumber: camera.serialNumber ?? '')) d,
    ];
    if (matches.isEmpty || !context.mounted) return;
    final where = matches.map((d) => '« ${d.name} » (${controller.path(d.projectId)})').join(', ');
    final ok = await confirmDialog(
      context,
      title: 'Mettre à jour le projet ?',
      text: 'Cette caméra est enregistrée : $where. Remplacer son mot de passe enregistré par le nouveau ?',
      action: 'Mettre à jour',
    );
    if (!ok || !context.mounted || !await ensureUnlocked(context, controller)) return;
    try {
      await controller.saveDevices([
        for (final d in matches)
          d.withPassword(await controller.encrypt(password, d.id), username: username.isEmpty ? null : username),
      ]);
      if (context.mounted) showSnack(context, 'Mot de passe mis à jour dans le projet');
    } on Object catch (e) {
      if (context.mounted) showSnack(context, 'Enregistrement impossible : $e', error: true);
    }
  }
}

/// Caméra trouvée sur le réseau → appareil enregistré. Pour un appareil déjà
/// connu ([existing]), ce que l'utilisateur a saisi (emplacement, notes...) est gardé.
SavedDevice deviceFromCamera(
  DiscoveredCamera cam, {
  required String projectId,
  required String name,
  SavedDevice? existing,
  String username = '',
  Secret? password,
  ManagementProtocol? protocol,
}) {
  String pick(String? fresh, String? old) => fresh != null && fresh.isNotEmpty ? fresh : old ?? '';
  final known = cam.vendor != Vendor.unknown && cam.vendor != Vendor.onvifGeneric;
  return SavedDevice(
    id: existing?.id ?? newId(),
    projectId: projectId,
    name: name,
    kind: existing?.kind ?? DeviceKind.camera,
    brand: pick(known ? cam.vendor.label : null, existing?.brand),
    model: pick(cam.model, existing?.model),
    serialNumber: pick(cam.serialNumber, existing?.serialNumber),
    mac: pick(cam.mac, existing?.mac),
    firmware: pick(cam.firmware, existing?.firmware),
    location: existing?.location ?? '',
    ip: cam.ip,
    subnetMask: pick(cam.subnetMask, existing?.subnetMask),
    gateway: pick(cam.gateway, existing?.gateway),
    dhcp: cam.dhcp ?? existing?.dhcp ?? false,
    httpPort: cam.httpPort ?? existing?.httpPort,
    httpsPort: cam.httpsPort ?? existing?.httpsPort,
    sdkPort: cam.sdkPort ?? existing?.sdkPort,
    rtspPort: cam.rtspPort ?? existing?.rtspPort,
    protocol: protocol?.name ?? existing?.protocol,
    onvifUrl: pick(cam.onvifXAddrs.firstOrNull, existing?.onvifUrl),
    username: pick(username, existing?.username),
    password: password ?? existing?.password,
    notes: existing?.notes ?? '',
    extras: existing?.extras ?? const {},
  );
}

/// Appareil enregistré → caméra utilisable par la fiche de configuration.
DiscoveredCamera cameraFromDevice(SavedDevice d) {
  final onvif = Uri.tryParse(d.onvifUrl);
  return DiscoveredCamera(
    ip: d.ip,
    vendor: Vendor.fromText('${d.brand} ${d.model}'),
    model: d.model.isEmpty ? null : d.model,
    serialNumber: d.serialNumber.isEmpty ? null : d.serialNumber,
    mac: d.mac.isEmpty ? null : d.mac,
    firmware: d.firmware.isEmpty ? null : d.firmware,
    subnetMask: d.subnetMask.isEmpty ? null : d.subnetMask,
    gateway: d.gateway.isEmpty ? null : d.gateway,
    dhcp: d.dhcp,
    httpPort: d.httpPort,
    httpsPort: d.httpsPort,
    sdkPort: d.sdkPort,
    rtspPort: d.rtspPort,
    name: d.name,
    // L'adresse IP a pu être corrigée à la main depuis l'enregistrement.
    onvifXAddrs: onvif == null || !onvif.hasAuthority ? const [] : ['${onvif.replace(host: d.ip)}'],
  );
}

class _SaveDialog extends StatefulWidget {
  const _SaveDialog({
    required this.controller,
    required this.cameras,
    required this.username,
    required this.password,
    required this.protocol,
  });

  final ProjectsController controller;
  final List<DiscoveredCamera> cameras;
  final String username;
  final String password;
  final ManagementProtocol? protocol;

  @override
  State<_SaveDialog> createState() => _SaveDialogState();
}

class _SaveDialogState extends State<_SaveDialog> {
  late final _name = TextEditingController();
  late final _user = TextEditingController(text: widget.username);
  late final _pass = TextEditingController(text: widget.password);
  String? _project;
  String? _error;
  bool _busy = false;

  ProjectsController get c => widget.controller;
  bool get _single => widget.cameras.length == 1;

  @override
  void initState() {
    super.initState();
    _project = c.selected?.id;
    if (_single) {
      final cam = widget.cameras.single;
      final known = _known(cam);
      if (known != null) _project = known.projectId;
      _name.text = known?.name ?? _defaultName(cam);
    }
  }

  @override
  void dispose() {
    for (final t in [_name, _user, _pass]) {
      t.dispose();
    }
    super.dispose();
  }

  static String _defaultName(DiscoveredCamera cam) =>
      [cam.name, cam.model, '${cam.vendor.label} ${cam.ip}'].firstWhere((s) => s != null && s.trim().isNotEmpty)!;

  /// Déjà enregistrée, dans n'importe quel projet (MAC ou numéro de série).
  SavedDevice? _known(DiscoveredCamera cam) =>
      c.devices.where((d) => d.sameDeviceAs(mac: cam.mac ?? '', serialNumber: cam.serialNumber ?? '')).firstOrNull;

  SavedDevice? _existing(DiscoveredCamera cam, String project) => c
      .devicesIn(project)
      .where((d) => d.sameDeviceAs(mac: cam.mac ?? '', serialNumber: cam.serialNumber ?? '', ip: cam.ip))
      .firstOrNull;

  Future<void> _newProject() async {
    final id = await editProject(context, c, parentId: _project);
    if (id != null && mounted) setState(() => _project = id);
  }

  Future<void> _submit() async {
    final project = _project;
    if (project == null) return setState(() => _error = 'Choisissez ou créez un projet');
    if (_single && _name.text.trim().isEmpty) return setState(() => _error = 'Donnez un nom à la caméra');
    final pass = _pass.text;
    if (pass.isNotEmpty && !await ensureUnlocked(context, c)) return;
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final out = <SavedDevice>[];
      var updated = 0;
      for (final cam in widget.cameras) {
        final existing = _existing(cam, project);
        if (existing != null) updated++;
        final device = deviceFromCamera(
          cam,
          projectId: project,
          name: _single ? _name.text.trim() : existing?.name ?? _defaultName(cam),
          existing: existing,
          username: _user.text.trim(),
          protocol: widget.protocol,
        );
        out.add(pass.isEmpty ? device : device.withPassword(await c.encrypt(pass, device.id)));
      }
      await c.saveDevices(out);
      final added = out.length - updated;
      if (mounted) {
        Navigator.pop(
          context,
          '${c.path(project)} : ${[if (added > 0) '$added appareil${added > 1 ? 's' : ''} ajouté${added > 1 ? 's' : ''}', if (updated > 0) '$updated mis à jour'].join(', ')}',
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Enregistrement impossible : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final project = _project;
    final update = _single && project != null && _existing(widget.cameras.single, project) != null;
    return AlertDialog(
      title: Text(_single ? 'Enregistrer dans un projet' : 'Enregistrer ${widget.cameras.length} caméras'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.projects.isNotEmpty)
                ProjectPicker(controller: c, value: _project, onChanged: (v) => setState(() => _project = v)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('newProject'),
                  onPressed: _newProject,
                  icon: const Icon(Icons.add),
                  label: Text(_project == null ? 'Nouveau projet' : 'Nouveau sous-projet'),
                ),
              ),
              const SizedBox(height: 8),
              if (_single) ...[LabeledField('Nom', _name, key: const Key('cameraName')), const SizedBox(height: 14)],
              LabeledField('Utilisateur', _user, hint: 'admin'),
              const SizedBox(height: 14),
              LabeledField(
                _single ? 'Mot de passe' : 'Mot de passe commun',
                _pass,
                key: const Key('cameraPassword'),
                password: true,
                helper: 'Facultatif. Enregistré chiffré.',
              ),
              if (update)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Déjà dans ce projet : la fiche sera mise à jour.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ),
              if (_busy) const LinearProgressIndicator(color: DashTheme.green),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          key: const Key('cameraSave'),
          onPressed: _busy ? null : _submit,
          child: Text(update ? 'Mettre à jour' : 'Enregistrer'),
        ),
      ],
    );
  }
}
