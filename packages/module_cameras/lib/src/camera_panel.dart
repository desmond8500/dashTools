import 'dart:async';

import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_ie/web_ie.dart';

import 'camera_registry.dart';
import 'imou_cloud_page.dart';
import 'ptz_control.dart';
import 'snapshot_feed.dart';

/// Que faire d'une caméra neuve, sans mot de passe.
String activationHint(Vendor v) =>
    'Cette caméra n\'est pas activée : activez-la d\'abord avec '
    '${switch (v) {
      Vendor.imou => 'l\'application Imou Life',
      Vendor.dahua => 'ConfigTool',
      _ => 'SADP',
    }} ou son interface web.';

const imouLoginHint =
    'Imou : utilisateur « admin », mot de passe = code de sécurité imprimé sur l\'étiquette de la caméra '
    '(pas celui du compte Imou Life).';

const imouAsleepHint =
    'Cette Imou ne répond pas sur le réseau local. Les modèles sur batterie se mettent en veille et n\'ont en général '
    'ni ONVIF ni accès web : leur image passe par le cloud Imou ou l\'application Imou Life.';

/// Ouvre la photo de [cam] par le cloud.
class ImouCloudButton extends StatelessWidget {
  const ImouCloudButton({super.key, required this.store, required this.camera});
  final ImouCloudStore store;
  final DiscoveredCamera camera;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => ImouCloudPage.open(context, store, deviceId: camera.serialNumber),
      icon: const Icon(Icons.cloud_outlined),
      label: const Text('Voir par le cloud Imou'),
    ),
  );
}

/// Ouvre l'interface web de [camera] dans le navigateur IE.
class CameraWebButton extends StatelessWidget {
  const CameraWebButton({super.key, required this.web, required this.camera});
  final WebOpener web;
  final DiscoveredCamera camera;

  Future<void> _open(BuildContext context) async {
    final url = IeBrowser.deviceAddress(camera.ip, httpPort: camera.httpPort, httpsPort: camera.httpsPort);
    if (url == null) return;
    try {
      await web.open(url, name: camera.name ?? '');
    } on IeBrowserException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message), backgroundColor: Theme.of(context).colorScheme.error));
    }
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => _open(context),
      icon: const Icon(Icons.language),
      label: const Text('Interface web (IE)'),
    ),
  );
}

/// Colonne « Détails de la caméra » : connexion, aperçu en direct, nom et
/// réseau. Les autres réglages (mot de passe, NTP, DNS, redémarrage) restent
/// sur la fiche complète ([onMore]). Dès 900 px de large, l'aperçu passe à
/// gauche des réglages.
class CameraPanel extends StatefulWidget {
  const CameraPanel({
    super.key,
    required this.camera,
    this.onMore,
    this.onChanged,
    this.registry,
    this.imouCloud,
    this.web,
    this.configuratorFactory,
    this.fullscreen = false,
    this.onToggleFullscreen,
  });

  final DiscoveredCamera camera;
  final VoidCallback? onMore;

  /// Infos de la caméra complétées ou modifiées (nom, adresse...).
  final VoidCallback? onChanged;
  final CameraRegistry? registry;
  final ImouCloudStore? imouCloud;

  /// Navigateur IE ; bouton masqué si `null`.
  final WebOpener? web;

  final bool fullscreen;

  /// Affiche ou quitte le plein écran ; bouton masqué si `null`.
  final VoidCallback? onToggleFullscreen;

  /// Injectable pour les tests.
  final CameraConfigurator Function(DiscoveredCamera, String user, String pass)? configuratorFactory;

  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> {
  final _user = TextEditingController(text: 'admin');
  final _pass = TextEditingController();
  final _name = TextEditingController();
  final _ip = TextEditingController();
  final _mask = TextEditingController();
  final _gw = TextEditingController();
  late final _port = TextEditingController(text: '${widget.camera.httpPort ?? 80}');
  late final _rtsp = TextEditingController(text: widget.camera.rtspPort?.toString() ?? '554');
  late final _https = TextEditingController(text: widget.camera.httpsPort?.toString() ?? '443');

  CameraConfigurator? _conf;
  NetworkConfig? _net;
  SnapshotFeed? _feed;
  PtzController? _ptz;
  bool _busy = false;

  /// Dernière connexion sans réponse exploitable (et non refusée).
  bool _unreachable = false;
  bool _obscure = true;
  bool _dhcp = false;
  int _tab = 0; // 0 = Général, 1 = Paramètres avancés, 2 = PTZ

  DiscoveredCamera get cam => widget.camera;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void dispose() {
    _feed?.dispose();
    _conf?.close();
    for (final c in [_user, _pass, _name, _ip, _mask, _gw, _port, _rtsp, _https]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() {
    _name.text = cam.name ?? '';
    _ip.text = _net?.ip ?? cam.ip;
    _mask.text = _net?.subnetMask ?? cam.subnetMask ?? '';
    _gw.text = _net?.gateway ?? cam.gateway ?? '';
    _dhcp = _net?.dhcp ?? cam.dhcp ?? false;
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? Theme.of(context).colorScheme.error : null));
  }

  Future<void> _connect() async {
    _conf?.close();
    final f =
        widget.configuratorFactory ??
        (DiscoveredCamera c, String u, String p) => CameraConfigurator(c, username: u, password: p);
    final conf = f(cam, _user.text.trim(), _pass.text);
    setState(() {
      _busy = true;
      _unreachable = false;
    });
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
        _net = net;
        cam.applyNetwork(net);
        _reset();
        _feed?.dispose();
        _feed = SnapshotFeed(conf)..addListener(() => setState(() {}));
      });
      widget.onChanged?.call();
      unawaited(_detectPtz(conf));
    } on CameraException catch (e) {
      conf.close();
      if (mounted) setState(() => _unreachable = !e.isAuthError);
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Onglet PTZ affiché si la caméra se dit motorisée.
  Future<void> _detectPtz(CameraConfigurator conf) async {
    final ptz = await conf.ptz();
    if (mounted && ptz != null && conf == _conf) setState(() => _ptz = ptz);
  }

  Future<void> _save() async {
    final conf = _conf;
    if (conf == null) return;
    final name = _name.text.trim();
    final net = _net;
    final networkChanged =
        net != null &&
        (net.dhcp != _dhcp ||
            (!_dhcp &&
                (net.ip != _ip.text.trim() ||
                    net.subnetMask != _mask.text.trim() ||
                    (net.gateway ?? '') != _gw.text.trim())));
    if (networkChanged) {
      if (!_dhcp) {
        if (!isValidIpv4(_ip.text)) return _snack('Adresse IP invalide', error: true);
        if (!isValidIpv4(_mask.text)) return _snack('Masque invalide', error: true);
        if (_gw.text.trim().isNotEmpty && !isValidIpv4(_gw.text)) return _snack('Passerelle invalide', error: true);
      }
      if (!await _confirm(
        '${_dhcp ? 'Passer la caméra en DHCP' : 'Appliquer la nouvelle adresse ${_ip.text.trim()}'} ?\n'
        'La caméra peut devenir injoignable depuis ce poste si elle n\'est plus sur votre réseau.',
      )) {
        return;
      }
    }
    setState(() => _busy = true);
    try {
      final done = <String>[];
      if (name.isNotEmpty && name != (cam.name ?? '')) {
        await conf.setName(name);
        cam.name = name;
        done.add('nom');
      }
      if (networkChanged) {
        final cfg = _dhcp
            ? net.copyWith(dhcp: true)
            : net.copyWith(
                ip: _ip.text.trim(),
                subnetMask: _mask.text.trim(),
                gateway: _gw.text.trim().isEmpty ? null : _gw.text.trim(),
                dhcp: false,
              );
        final reboot = await conf.setNetwork(cfg);
        _net = cfg;
        cam.applyNetwork(cfg);
        if (!_dhcp) cam.ip = cfg.ip;
        done.add(reboot ? 'réseau (redémarrage nécessaire)' : 'réseau');
      }
      if (done.isNotEmpty) widget.onChanged?.call();
      _snack(done.isEmpty ? 'Aucune modification' : 'Enregistré : ${done.join(', ')}');
    } on CameraException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  void _fullscreen() {
    final img = _feed?.image;
    if (img == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        child: InkWell(
          onTap: () => Navigator.pop(ctx),
          child: Image.memory(img, fit: BoxFit.contain, gaplessPlayback: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connected = _conf != null;
    return AbsorbPointer(
      absorbing: _busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Détails de la caméra', style: theme.textTheme.titleLarge)),
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(color: DashTheme.online, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                'En ligne',
                style: theme.textTheme.titleMedium?.copyWith(color: DashTheme.green, fontWeight: FontWeight.w700),
              ),
              if (widget.onToggleFullscreen case final toggle?) ...[
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('panelFullscreen'),
                  tooltip: widget.fullscreen ? 'Quitter le plein écran (Échap)' : 'Détails en plein écran',
                  onPressed: toggle,
                  icon: Icon(widget.fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          if (_busy) const LinearProgressIndicator(color: DashTheme.green),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final settings = connected ? _form(context) : _login(context);
                if (box.maxWidth < 900) {
                  return ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      _preview(context, connected),
                      const SizedBox(height: 10),
                      ..._identity(context),
                      const SizedBox(height: 14),
                      ...settings,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Toute la largeur, sauf si la hauteur manque.
                          Flexible(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: 1,
                              child: _preview(context, connected),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ..._identity(context),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 2,
                      child: ListView(padding: EdgeInsets.zero, children: settings),
                    ),
                  ],
                );
              },
            ),
          ),
          if (connected && _tab != 2) ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (widget.onMore != null)
                  TextButton.icon(
                    onPressed: widget.onMore,
                    icon: const Icon(Icons.tune),
                    label: const Text('Plus de réglages'),
                  ),
                OutlinedButton(
                  onPressed: () => setState(_reset),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(130, 52),
                    textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    foregroundColor: DashTheme.green,
                    side: const BorderSide(color: DashTheme.green, width: 1.5),
                  ),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  key: const Key('panelSave'),
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(150, 52),
                    textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  child: const Text('Enregistrer'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Marque et modèle, enregistrement dans un projet, accès au cloud.
  List<Widget> _identity(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            [cam.vendor.label, if (cam.model != null) cam.model!].join(' · '),
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (widget.registry != null)
            TextButton.icon(
              key: const Key('panelSaveToProject'),
              onPressed: () => widget.registry!.save(
                context,
                [cam],
                // Identifiants vérifiés par la caméra uniquement.
                username: _conf?.username ?? '',
                password: _conf?.password ?? '',
                protocol: _conf?.protocol,
              ),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Enregistrer dans un projet'),
            ),
        ],
      ),
      if (widget.web case final web?) CameraWebButton(web: web, camera: cam),
      if (widget.imouCloud case final store? when cam.vendor == Vendor.imou) ImouCloudButton(store: store, camera: cam),
    ];
  }

  Widget _preview(BuildContext context, bool connected) {
    final img = _feed?.image;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: const Color(0xFF1E293B),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (img != null)
                Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true)
              else
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.videocam_off_outlined, color: Colors.white54, size: 40),
                      const SizedBox(height: 8),
                      Text(
                        connected ? 'Aperçu indisponible pour cette caméra' : 'Connectez-vous pour voir l\'image',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              if (img != null) ...[
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: Color(0xFFEF4444), size: 10),
                        SizedBox(width: 6),
                        Text(
                          'DIRECT',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: IconButton.filled(
                    tooltip: 'Agrandir l\'image',
                    onPressed: _fullscreen,
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    icon: const Icon(Icons.fullscreen, color: Colors.white),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _login(BuildContext context) => [
    if (cam.activated == false)
      Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(activationHint(cam.vendor))),
    if (cam.vendor == Vendor.imou) const Padding(padding: EdgeInsets.only(bottom: 12), child: Text(imouLoginHint)),
    if (cam.vendor == Vendor.imou && _unreachable)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(imouAsleepHint, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ),
    _row([
      _field('Utilisateur', _user),
      _field('Mot de passe', _pass, key: const Key('panelPassword'), password: true),
    ]),
    const SizedBox(height: 14),
    Align(
      alignment: Alignment.centerRight,
      child: FilledButton.icon(
        key: const Key('panelConnect'),
        onPressed: _connect,
        icon: const Icon(Icons.login),
        label: const Text('Se connecter'),
      ),
    ),
  ];

  List<Widget> _form(BuildContext context) => [
    _tabs(context),
    const SizedBox(height: 16),
    if (_tab == 0) ...[
      _field('Nom de la caméra', _name),
      const SizedBox(height: 12),
      _row([
        _field('Adresse IP', _ip, key: const Key('panelIp'), readOnly: _dhcp),
        _field('Masque', _mask, readOnly: _dhcp),
      ]),
      const SizedBox(height: 12),
      _row([_field('Passerelle', _gw, readOnly: _dhcp), _field('Port HTTP', _port, readOnly: true)]),
    ] else if (_tab == 2) ...[
      PtzControl(ptz: _ptz!, onActivity: _feed?.boost),
    ] else ...[
      Row(
        children: [
          Expanded(
            child: Text(
              'Activer le DHCP',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Switch(key: const Key('panelDhcp'), value: _dhcp, onChanged: (v) => setState(() => _dhcp = v)),
        ],
      ),
      const SizedBox(height: 8),
      _row([_field('Port RTSP', _rtsp, readOnly: true), _field('Port HTTPS', _https, readOnly: true)]),
      const SizedBox(height: 16),
      for (final (k, v) in [
        ('Numéro de série', cam.serialNumber),
        ('Adresse MAC', cam.mac),
        ('Version du firmware', cam.firmware),
      ])
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
              Expanded(child: SelectableText(v ?? '—')),
            ],
          ),
        ),
    ],
  ];

  /// Onglets Général / Paramètres avancés (soulignement vert).
  Widget _tabs(BuildContext context) {
    final theme = Theme.of(context);
    Widget tab(int i, String label) => Expanded(
      child: InkWell(
        key: Key('panelTab$i'),
        onTap: () => setState(() => _tab = i),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: _tab == i ? DashTheme.green : theme.colorScheme.outlineVariant,
                width: _tab == i ? 3 : 1.5,
              ),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: _tab == i ? DashTheme.green : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        tab(0, 'Général'),
        tab(1, _ptz == null ? 'Paramètres avancés' : 'Avancés'),
        if (_ptz != null) tab(2, 'PTZ'),
      ],
    );
  }

  Widget _row(List<Widget> children) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: children[0]),
      const SizedBox(width: 16),
      Expanded(child: children[1]),
    ],
  );

  Widget _field(String label, TextEditingController c, {Key? key, bool password = false, bool readOnly = false}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          key: key,
          controller: c,
          readOnly: readOnly,
          obscureText: password && _obscure,
          onSubmitted: password ? (_) => _connect() : null,
          decoration: InputDecoration(
            isDense: true,
            fillColor: readOnly ? theme.colorScheme.surfaceContainer : null,
            suffixIcon: password
                ? IconButton(
                    icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
