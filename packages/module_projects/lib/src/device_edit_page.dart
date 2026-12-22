import 'package:cam_net/cam_net.dart' show isValidIpv4;
import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:project_store/project_store.dart';

import 'projects_controller.dart';
import 'ui.dart';
import 'vault_dialogs.dart';

/// Ajout ou modification d'un appareil. Renvoie son id une fois enregistré.
class DeviceEditPage extends StatefulWidget {
  const DeviceEditPage({super.key, required this.controller, this.device, this.projectId});

  final ProjectsController controller;
  final SavedDevice? device;
  final String? projectId;

  @override
  State<DeviceEditPage> createState() => _DeviceEditPageState();
}

class _DeviceEditPageState extends State<DeviceEditPage> {
  final _all = <TextEditingController>[];
  TextEditingController _ctrl([String? text]) {
    final c = TextEditingController(text: text);
    _all.add(c);
    return c;
  }

  SavedDevice? get old => widget.device;

  late final _name = _ctrl(old?.name);
  late final _brand = _ctrl(old?.brand);
  late final _model = _ctrl(old?.model);
  late final _serial = _ctrl(old?.serialNumber);
  late final _firmware = _ctrl(old?.firmware);
  late final _location = _ctrl(old?.location);
  late final _ip = _ctrl(old?.ip);
  late final _mask = _ctrl(old?.subnetMask);
  late final _gw = _ctrl(old?.gateway);
  late final _mac = _ctrl(old?.mac);
  late final _http = _ctrl(old?.httpPort?.toString());
  late final _https = _ctrl(old?.httpsPort?.toString());
  late final _sdk = _ctrl(old?.sdkPort?.toString());
  late final _rtsp = _ctrl(old?.rtspPort?.toString());
  late final _user = _ctrl(old?.username);
  late final _pass = _ctrl();
  late final _notes = _ctrl(old?.notes);
  late final _extras = [for (final e in (old?.extras ?? const {}).entries) (_ctrl(e.key), _ctrl(e.value))];

  late DeviceKind _kind = old?.kind ?? DeviceKind.camera;
  late String? _project = old?.projectId ?? widget.projectId;
  late bool _dhcp = old?.dhcp ?? false;
  bool _clearPassword = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  String? _issue() {
    if (_name.text.trim().isEmpty) return 'Donnez un nom à l\'appareil';
    if (_project == null) return 'Choisissez un projet';
    for (final (label, c) in [('Adresse IP', _ip), ('Masque', _mask), ('Passerelle', _gw)]) {
      final v = c.text.trim();
      if (v.isNotEmpty && !isValidIpv4(v)) return '$label : « $v » n\'est pas valide';
    }
    for (final (label, c) in [('HTTP', _http), ('HTTPS', _https), ('SDK', _sdk), ('RTSP', _rtsp)]) {
      final v = c.text.trim();
      if (v.isEmpty) continue;
      final n = int.tryParse(v);
      if (n == null || n < 1 || n > 65535) return 'Port $label : entre 1 et 65535';
    }
    final names = <String>{};
    for (final (k, v) in _extras) {
      final name = k.text.trim();
      if (name.isEmpty && v.text.trim().isNotEmpty) return 'Donnez un nom à la caractéristique « ${v.text.trim()} »';
      if (name.isNotEmpty && !names.add(name)) return 'La caractéristique « $name » est en double';
    }
    return null;
  }

  Future<void> _save() async {
    final issue = _issue();
    if (issue != null) return showSnack(context, issue, error: true);
    final c = widget.controller;
    final id = old?.id ?? newId();
    if (_pass.text.isNotEmpty && !await ensureUnlocked(context, c)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final password = _pass.text.isNotEmpty
          ? await c.encrypt(_pass.text, id)
          : _clearPassword
          ? null
          // Relu ici : le coffre a pu être réinitialisé pendant la saisie.
          : c.device(id)?.password;
      await c.saveDevices([
        SavedDevice(
          id: id,
          projectId: _project!,
          name: _name.text.trim(),
          kind: _kind,
          brand: _brand.text.trim(),
          model: _model.text.trim(),
          serialNumber: _serial.text.trim(),
          mac: _mac.text.trim(),
          firmware: _firmware.text.trim(),
          location: _location.text.trim(),
          ip: _ip.text.trim(),
          subnetMask: _mask.text.trim(),
          gateway: _gw.text.trim(),
          dhcp: _dhcp,
          httpPort: int.tryParse(_http.text.trim()),
          httpsPort: int.tryParse(_https.text.trim()),
          sdkPort: int.tryParse(_sdk.text.trim()),
          rtspPort: int.tryParse(_rtsp.text.trim()),
          protocol: old?.protocol,
          onvifUrl: old?.onvifUrl ?? '',
          username: _user.text.trim(),
          password: password,
          notes: _notes.text.trim(),
          extras: {
            for (final (k, v) in _extras)
              if (k.text.trim().isNotEmpty) k.text.trim(): v.text.trim(),
          },
        ),
      ]);
      if (mounted) Navigator.pop(context, id);
    } on Object catch (e) {
      if (mounted) showSnack(context, 'Enregistrement impossible : $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final number = TextInputType.number;
    return Scaffold(
      appBar: AppBar(title: Text(old == null ? 'Nouvel appareil' : 'Modifier l\'appareil')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  DashContentWidth(
                    child: ResponsiveGrid(
                      minColumnWidth: 380,
                      maxColumns: 3,
                      weights: const [4, 3, 3, 3],
                      children: [
                        _section('Appareil', [
                          LabeledField('Nom', _name, key: const Key('deviceName'), autofocus: old == null),
                          ProjectPicker(
                            controller: widget.controller,
                            value: _project,
                            onChanged: (v) => setState(() => _project = v),
                          ),
                          Labeled(
                            'Type',
                            child: DropdownButtonFormField<DeviceKind>(
                              initialValue: _kind,
                              isExpanded: true,
                              decoration: const InputDecoration(isDense: true),
                              items: [
                                for (final k in DeviceKind.values) DropdownMenuItem(value: k, child: Text(k.label)),
                              ],
                              onChanged: (v) => setState(() => _kind = v ?? _kind),
                            ),
                          ),
                          _pair(LabeledField('Marque', _brand), LabeledField('Modèle', _model)),
                          _pair(LabeledField('N° de série', _serial), LabeledField('Firmware', _firmware)),
                          LabeledField('Emplacement', _location, hint: 'Hall d\'entrée, plafond'),
                        ]),
                        _section('Accès', [
                          LabeledField('Utilisateur', _user, key: const Key('deviceUser')),
                          LabeledField(
                            'Mot de passe',
                            _pass,
                            key: const Key('devicePassword'),
                            password: true,
                            enabled: !_clearPassword,
                            helper: old?.password == null
                                ? 'Enregistré chiffré, protégé par votre mot de passe maître.'
                                : 'Laisser vide pour garder le mot de passe enregistré.',
                          ),
                          if (old?.password != null)
                            CheckboxListTile(
                              value: _clearPassword,
                              onChanged: (v) => setState(() {
                                _clearPassword = v ?? false;
                                if (_clearPassword) _pass.clear();
                              }),
                              title: const Text('Effacer le mot de passe enregistré'),
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                            ),
                        ]),
                        _section('Réseau', [
                          SwitchListTile(
                            value: _dhcp,
                            onChanged: (v) => setState(() => _dhcp = v),
                            title: const Text('DHCP'),
                            contentPadding: EdgeInsets.zero,
                          ),
                          _pair(
                            LabeledField('Adresse IP', _ip, key: const Key('deviceIp'), hint: '192.168.1.64'),
                            LabeledField('Masque', _mask, hint: '255.255.255.0'),
                          ),
                          _pair(LabeledField('Passerelle', _gw), LabeledField('MAC', _mac)),
                          _pair(
                            LabeledField('Port HTTP', _http, keyboardType: number),
                            LabeledField('Port HTTPS', _https, keyboardType: number),
                          ),
                          _pair(
                            LabeledField('Port SDK', _sdk, keyboardType: number),
                            LabeledField('Port RTSP', _rtsp, keyboardType: number),
                          ),
                        ]),
                        _section('Autres caractéristiques', [
                          for (final e in _extras)
                            Row(
                              key: ObjectKey(e),
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(child: LabeledField('Nom', e.$1, hint: 'VLAN')),
                                const SizedBox(width: 12),
                                Expanded(child: LabeledField('Valeur', e.$2, hint: '20')),
                                IconButton(
                                  tooltip: 'Retirer',
                                  onPressed: () => setState(() => _extras.remove(e)),
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              key: const Key('addExtra'),
                              onPressed: () => setState(() => _extras.add((_ctrl(), _ctrl()))),
                              icon: const Icon(Icons.add),
                              label: const Text('Ajouter une caractéristique'),
                            ),
                          ),
                          LabeledField('Notes', _notes, maxLines: 4),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(color: DashTheme.green),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
                      FilledButton(key: const Key('deviceSave'), onPressed: _save, child: const Text('Enregistrer')),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 12),
      Expanded(child: b),
    ],
  );

  Widget _section(String title, List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          for (final c in children) Padding(padding: const EdgeInsets.only(top: 14), child: c),
        ],
      ),
    ),
  );
}
