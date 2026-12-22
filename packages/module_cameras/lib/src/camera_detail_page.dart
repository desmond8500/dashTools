import 'dart:async';

import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_ie/web_ie.dart';

import 'camera_panel.dart' show CameraWebButton, ImouCloudButton, activationHint, imouLoginHint;
import 'camera_registry.dart';
import 'imou_cloud_page.dart';
import 'ptz_control.dart';
import 'snapshot_feed.dart';

/// Connexion à une caméra et reconfiguration.
class CameraDetailPage extends StatefulWidget {
  const CameraDetailPage({
    super.key,
    required this.camera,
    this.registry,
    this.imouCloud,
    this.web,
    this.username,
    this.password,
    this.protocol,
    this.configuratorFactory,
  });

  final DiscoveredCamera camera;
  final CameraRegistry? registry;
  final ImouCloudStore? imouCloud;
  final WebOpener? web;

  /// Identifiants déjà connus (caméra enregistrée dans un projet).
  final String? username;
  final String? password;
  final ManagementProtocol? protocol;

  /// Injectable pour les tests.
  final CameraConfigurator Function(DiscoveredCamera, String user, String pass, ManagementProtocol)?
  configuratorFactory;

  @override
  State<CameraDetailPage> createState() => _CameraDetailPageState();
}

class _CameraDetailPageState extends State<CameraDetailPage> {
  late final _user = TextEditingController(text: widget.username ?? 'admin');
  late final _pass = TextEditingController(text: widget.password);
  final _ip = TextEditingController();
  final _mask = TextEditingController();
  final _gw = TextEditingController();
  final _dns1 = TextEditingController();
  final _dns2 = TextEditingController();
  final _newPass = TextEditingController();
  final _newPass2 = TextEditingController();
  final _name = TextEditingController();
  final _ntp = TextEditingController(text: 'pool.ntp.org');

  late ManagementProtocol _protocol;
  CameraConfigurator? _conf;
  PtzController? _ptz;
  SnapshotFeed? _ptzFeed;
  bool _dhcp = false;

  /// Mot de passe changé depuis la connexion.
  String? _savedPassword;
  bool _busy = false;
  bool _obscure = true;

  DiscoveredCamera get cam => widget.camera;

  @override
  void initState() {
    super.initState();
    _protocol = widget.protocol ?? CameraConfigurator(cam, username: '', password: '').protocol;
    _ip.text = cam.ip;
    _mask.text = cam.subnetMask ?? '';
    _gw.text = cam.gateway ?? '';
    _name.text = cam.name ?? '';
  }

  /// À appeler avant de fermer ou remplacer [_conf].
  void _clearPtz() {
    _ptzFeed?.dispose();
    _ptzFeed = null;
    _ptz = null;
  }

  /// Carte PTZ affichée si la caméra se dit motorisée.
  Future<void> _detectPtz(CameraConfigurator conf) async {
    final ptz = await conf.ptz();
    if (!mounted || ptz == null || conf != _conf) return;
    setState(() {
      _ptz = ptz;
      _ptzFeed = SnapshotFeed(conf)..addListener(() => setState(() {}));
    });
  }

  @override
  void dispose() {
    _clearPtz();
    _conf?.close();
    for (final c in [_user, _pass, _ip, _mask, _gw, _dns1, _dns2, _newPass, _newPass2, _name, _ntp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(String label, Future<String?> Function(CameraConfigurator c) action) async {
    final conf = _conf;
    if (conf == null) return;
    setState(() => _busy = true);
    try {
      final msg = await action(conf);
      _snack(msg ?? '$label : OK');
    } on CameraException catch (e) {
      _snack('$label : ${e.message}', error: true);
    } on Object catch (e) {
      _snack('$label : $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? Theme.of(context).colorScheme.error : null));
  }

  Future<void> _connect() async {
    setState(_clearPtz);
    _conf?.close();
    final f =
        widget.configuratorFactory ??
        (DiscoveredCamera c, String u, String p, ManagementProtocol pr) =>
            CameraConfigurator(c, username: u, password: p, protocol: pr);
    final conf = f(cam, _user.text.trim(), _pass.text, _protocol);
    setState(() => _busy = true);
    try {
      await conf.refreshInfo();
      NetworkConfig? net;
      try {
        net = await conf.getNetwork();
      } on CameraException {
        net = null;
      }
      if (!mounted) return conf.close();
      setState(() {
        _conf = conf;
        _savedPassword = null;
        cam.applyNetwork(net);
        if (net != null) {
          _ip.text = net.ip;
          _mask.text = net.subnetMask;
          _gw.text = net.gateway ?? '';
          _dns1.text = net.primaryDns ?? '';
          _dns2.text = net.secondaryDns ?? '';
          _dhcp = net.dhcp;
        }
        _name.text = cam.name ?? _name.text;
      });
      unawaited(_detectPtz(conf));
      _snack('Connecté à ${cam.ip}');
    } on CameraException catch (e) {
      conf.close();
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = _conf != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(cam.displayName ?? '${cam.vendor.label} · ${cam.ip}'),
        actions: [
          if (widget.registry != null)
            IconButton(
              key: const Key('saveToProject'),
              tooltip: 'Enregistrer dans un projet',
              onPressed: () => widget.registry!.save(
                context,
                [cam],
                username: _conf?.username ?? '',
                password: _savedPassword ?? _conf?.password ?? '',
                protocol: _conf?.protocol,
              ),
              icon: const Icon(Icons.create_new_folder_outlined),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
            DashContentWidth(
              child: ResponsiveGrid(
                minColumnWidth: 380,
                maxColumns: connected ? 3 : 2,
                // Hauteurs relatives estimées, pour équilibrer les colonnes.
                weights: connected ? [2, 2.5, if (_ptz != null) 5, 3.5, 2.5, 1.5, 1.5, 1] : const [2, 2.5],
                children: [
                  _infoCard(context),
                  _section(context, 'Connexion', [
                    if (cam.activated == false)
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(activationHint(cam.vendor))),
                    if (cam.vendor == Vendor.imou)
                      const Padding(padding: EdgeInsets.only(bottom: 8), child: Text(imouLoginHint)),
                    if (widget.web case final web?) CameraWebButton(web: web, camera: cam),
                    if (widget.imouCloud case final store? when cam.vendor == Vendor.imou)
                      ImouCloudButton(store: store, camera: cam),
                    SegmentedButton<ManagementProtocol>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: ManagementProtocol.isapi, label: Text('ISAPI')),
                        ButtonSegment(value: ManagementProtocol.dahuaCgi, label: Text('CGI Dahua')),
                        ButtonSegment(value: ManagementProtocol.onvif, label: Text('ONVIF')),
                      ],
                      selected: {_protocol},
                      onSelectionChanged: (s) => setState(() {
                        _protocol = s.first;
                        _clearPtz();
                        _conf?.close();
                        _conf = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    _field(_user, 'Utilisateur'),
                    TextField(
                      key: const Key('password'),
                      controller: _pass,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'Mot de passe',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      onSubmitted: (_) => _connect(),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('connect'),
                      onPressed: _connect,
                      icon: Icon(connected ? Icons.check_circle : Icons.login),
                      label: Text(connected ? 'Connecté · reconnecter' : 'Se connecter'),
                    ),
                  ]),
                  if (connected) ...[
                    if (_ptz case final ptz?) _ptzCard(context, ptz),
                    _networkCard(context),
                    _passwordCard(context),
                    _section(context, 'Nom de l\'appareil', [
                      _field(_name, 'Nom'),
                      _apply(
                        () => _run('Nom', (c) async {
                          await c.setName(_name.text.trim());
                          if (mounted) setState(() => cam.name = _name.text.trim());
                          return null;
                        }),
                      ),
                    ]),
                    _section(context, 'Heure (NTP)', [
                      _field(_ntp, 'Serveur NTP'),
                      _apply(
                        () => _run('NTP', (c) async {
                          await c.setNtp(_ntp.text.trim());
                          return null;
                        }),
                      ),
                    ]),
                    _section(context, 'Maintenance', [
                      OutlinedButton.icon(
                        onPressed: () async {
                          if (await _confirm('Redémarrer la caméra ${cam.ip} ?')) {
                            await _run('Redémarrage', (c) async {
                              await c.reboot();
                              return 'Redémarrage lancé';
                            });
                          }
                        },
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('Redémarrer'),
                      ),
                    ]),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoCard(BuildContext context) {
    final rows = <(String, String?)>[
      ('Nom', cam.displayName),
      ('Adresse IP', cam.ip),
      ('Marque', cam.vendor.label),
      ('Modèle', cam.model),
      ('N° de série', cam.serialNumber),
      ('MAC', cam.mac),
      ('Firmware', cam.firmware),
      (
        'Ports',
        [
          if (cam.httpPort != null) 'HTTP ${cam.httpPort}',
          if (cam.httpsPort != null) 'HTTPS ${cam.httpsPort}',
          if (cam.sdkPort != null) 'SDK ${cam.sdkPort}',
          if (cam.rtspPort != null) 'RTSP ${cam.rtspPort}',
        ].join(', '),
      ),
      ('Trouvée via', cam.sources.map((s) => s.label).join(' + ')),
    ];
    return _section(context, 'Informations', [
      for (final (k, v) in rows)
        if (v != null && v.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 110, child: Text(k, style: Theme.of(context).textTheme.bodySmall)),
                Expanded(child: SelectableText(v)),
              ],
            ),
          ),
    ]);
  }

  Widget _ptzCard(BuildContext context, PtzController ptz) {
    final image = _ptzFeed?.image;
    return _section(context, 'Orientation et zoom (PTZ)', [
      if (image != null) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Image.memory(image, fit: BoxFit.cover, gaplessPlayback: true),
          ),
        ),
        const SizedBox(height: 12),
      ],
      PtzControl(ptz: ptz, onActivity: _ptzFeed?.boost),
    ]);
  }

  Widget _networkCard(BuildContext context) {
    return _section(context, 'Réseau', [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('DHCP'),
        value: _dhcp,
        onChanged: (v) => setState(() => _dhcp = v),
      ),
      if (!_dhcp) ...[
        _field(_ip, 'Adresse IP', key: const Key('ip')),
        _field(_mask, 'Masque'),
        _field(_gw, 'Passerelle'),
      ],
      _field(_dns1, 'DNS principal'),
      _field(_dns2, 'DNS secondaire'),
      _apply(() async {
        final err = _validateNetwork();
        if (err != null) return _snack(err, error: true);
        final target = _dhcp ? 'DHCP' : _ip.text.trim();
        if (!await _confirm(
          'Appliquer la nouvelle configuration réseau ($target) ?\n'
          'La caméra peut devenir injoignable depuis ce poste si la nouvelle adresse n\'est pas sur votre réseau.',
        )) {
          return;
        }
        await _run('Réseau', (c) async {
          final cfg = NetworkConfig(
            ip: _ip.text.trim(),
            subnetMask: _mask.text.trim(),
            gateway: _gw.text.trim().isEmpty ? null : _gw.text.trim(),
            dhcp: _dhcp,
            primaryDns: _dns1.text.trim().isEmpty ? null : _dns1.text.trim(),
            secondaryDns: _dns2.text.trim().isEmpty ? null : _dns2.text.trim(),
          );
          final reboot = await c.setNetwork(cfg);
          cam.applyNetwork(cfg);
          if (!_dhcp) cam.ip = _ip.text.trim();
          return reboot ? 'Réseau enregistré : redémarrage nécessaire' : 'Réseau enregistré';
        });
      }, key: const Key('applyNetwork')),
    ]);
  }

  String? _validateNetwork() {
    if (!_dhcp) {
      if (!isValidIpv4(_ip.text)) return 'Adresse IP invalide';
      if (!isValidIpv4(_mask.text)) return 'Masque invalide';
      if (_gw.text.trim().isNotEmpty && !isValidIpv4(_gw.text)) return 'Passerelle invalide';
    }
    for (final d in [_dns1.text, _dns2.text]) {
      if (d.trim().isNotEmpty && !isValidIpv4(d)) return 'DNS invalide : $d';
    }
    return null;
  }

  Widget _passwordCard(BuildContext context) {
    return _section(context, 'Mot de passe', [
      _field(_newPass, 'Nouveau mot de passe', obscure: true),
      _field(_newPass2, 'Confirmer', obscure: true),
      Text(
        '8 à ${cam.vendor.isDahuaFamily ? 32 : 16} caractères, au moins deux types parmi : chiffres, minuscules, majuscules, symboles'
        '${cam.vendor.isDahuaFamily ? ' (sauf \' " ; : &)' : ''}.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      _apply(() async {
        final p = _newPass.text;
        if (p != _newPass2.text) return _snack('Les mots de passe ne correspondent pas', error: true);
        final err = passwordIssue(p, vendor: cam.vendor);
        if (err != null) return _snack(err, error: true);
        var changed = false;
        await _run('Mot de passe', (c) async {
          await c.changePassword(p);
          changed = true;
          _savedPassword = p;
          _pass.text = p;
          return 'Mot de passe changé (reconnectez-vous avec le nouveau)';
        });
        // Sinon le projet garderait un mot de passe qui ne marche plus.
        if (!changed || !context.mounted) return;
        await widget.registry?.passwordChanged(context, cam, _conf?.username ?? '', p);
      }),
    ]);
  }

  Future<bool> _confirm(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
          ],
        ),
      ) ??
      false;

  Widget _section(BuildContext context, String title, List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  Widget _field(TextEditingController c, String label, {bool obscure = false, Key? key}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key,
      controller: c,
      obscureText: obscure,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    ),
  );

  Widget _apply(VoidCallback onPressed, {Key? key}) => Align(
    alignment: Alignment.centerRight,
    child: FilledButton.tonal(key: key, onPressed: onPressed, child: const Text('Appliquer')),
  );
}

/// Règle de complexité du fabricant ; `null` si le mot de passe est acceptable.
String? passwordIssue(String p, {Vendor vendor = Vendor.hikvision}) {
  final max = vendor.isDahuaFamily ? 32 : 16;
  if (p.length < 8 || p.length > max) return 'Le mot de passe doit faire 8 à $max caractères';
  if (vendor.isDahuaFamily && p.contains(RegExp('[\'";:&]'))) return 'Caractères interdits : \' " ; : &';
  final kinds = [
    RegExp(r'\d'),
    RegExp('[a-z]'),
    RegExp('[A-Z]'),
    RegExp(r'[^A-Za-z0-9]'),
  ].where((r) => r.hasMatch(p)).length;
  if (kinds < 2) return 'Utilisez au moins deux types de caractères';
  return null;
}
