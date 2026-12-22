import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Compte Imou Open Platform enregistré hors du module (coffre des projets).
abstract class ImouCloudStore {
  Future<void> load();

  /// Un compte est enregistré (lisible sans déverrouiller le coffre).
  bool get saved;

  /// `null` sans compte, ou si l'utilisateur refuse de déverrouiller le coffre.
  Future<ImouCredentials?> read(BuildContext context);

  /// `false` si l'utilisateur annule.
  Future<bool> write(BuildContext context, ImouCredentials credentials);
  Future<void> forget();
}

/// Photos des caméras Imou par le cloud, dont les modèles sur batterie.
///
/// Une photo n'est demandée que sur action de l'utilisateur : elle réveille la
/// caméra, use sa batterie et compte dans le quota du compte.
class ImouCloudPage extends StatefulWidget {
  const ImouCloudPage({super.key, required this.store, this.deviceId, this.clientFactory});

  final ImouCloudStore store;

  /// Numéro de série de la caméra à afficher d'emblée.
  final String? deviceId;

  /// Injectable pour les tests.
  final ImouCloudClient Function(ImouCredentials)? clientFactory;

  static Future<void> open(BuildContext context, ImouCloudStore store, {String? deviceId}) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => ImouCloudPage(store: store, deviceId: deviceId)));

  @override
  State<ImouCloudPage> createState() => _ImouCloudPageState();
}

class _ImouCloudPageState extends State<ImouCloudPage> {
  final _appId = TextEditingController();
  final _secret = TextEditingController();
  ImouRegion _region = ImouRegion.europe;

  ImouCloudClient? _client;
  List<ImouCloudCamera> _cameras = const [];
  ImouCloudCamera? _selected;
  Uint8List? _image;
  DateTime? _takenAt;
  String? _error;
  bool _loading = true;
  bool _snapping = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    _client?.close();
    _appId.dispose();
    _secret.dispose();
    super.dispose();
  }

  ImouCloudClient _connect(ImouCredentials c) => (widget.clientFactory ?? ImouCloudClient.new)(c);

  /// Lit le compte enregistré, puis la liste des caméras.
  Future<void> _open() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.store.load();
      if (!mounted) return;
      final credentials = widget.store.saved ? await widget.store.read(context) : null;
      if (!mounted) return;
      if (credentials != null) {
        _client?.close();
        final client = _client = _connect(credentials);
        final cameras = await client.cameras();
        if (!mounted) return;
        _show(cameras);
      } else if (widget.store.saved) {
        _error = 'Compte Imou verrouillé : entrez le mot de passe maître pour l\'utiliser.';
      }
    } on Object catch (e) {
      _error = _text(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(List<ImouCloudCamera> cameras) {
    _cameras = cameras;
    final id = widget.deviceId;
    if (id == null || _selected != null) return;
    final cam = cameras.where((c) => c.deviceId == id).firstOrNull;
    if (cam == null) {
      _error = 'La caméra $id n\'est pas dans ce compte Imou.';
    } else {
      _snap(cam);
    }
  }

  /// Vérifie le compte auprès d'Imou avant de l'enregistrer.
  Future<void> _saveAccount() async {
    final credentials = ImouCredentials(
      appId: _appId.text.trim(),
      appSecret: _secret.text.trim(),
      region: _region,
    );
    if (credentials.appId.isEmpty || credentials.appSecret.isEmpty) {
      return setState(() => _error = 'Remplissez l\'App ID et l\'App Secret');
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final client = _connect(credentials);
    var kept = false;
    try {
      final cameras = await client.cameras();
      if (!mounted || !await widget.store.write(context, credentials) || !mounted) return;
      kept = true;
      _client?.close();
      _client = client;
      _editing = false;
      _secret.clear();
      _show(cameras);
    } on Object catch (e) {
      _error = _text(e);
    } finally {
      if (!kept) client.close();
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forget() async {
    try {
      await widget.store.forget();
      _client?.close();
      if (!mounted) return;
      setState(() {
        _client = null;
        _cameras = const [];
        _selected = null;
        _image = null;
        _error = null;
        _editing = false;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = _text(e));
    }
  }

  Future<void> _snap(ImouCloudCamera cam) async {
    final client = _client;
    if (client == null || _snapping) return;
    setState(() {
      if (cam != _selected) _image = null;
      _selected = cam;
      _snapping = true;
      _error = null;
    });
    try {
      final bytes = Uint8List.fromList(await client.snapshot(cam));
      if (!mounted) return;
      _image = bytes;
      _takenAt = DateTime.now();
    } on Object catch (e) {
      _error = _text(e);
    } finally {
      if (mounted) setState(() => _snapping = false);
    }
  }

  static String _text(Object e) => e is CameraException ? e.message : '$e';

  @override
  Widget build(BuildContext context) {
    final form = !_loading && (_editing || !widget.store.saved);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cloud Imou'),
        actions: [
          if (_client != null && !_editing) ...[
            IconButton(
              tooltip: 'Actualiser la liste',
              onPressed: _loading || _snapping ? null : _open,
              icon: const Icon(Icons.refresh),
            ),
          ],
          if (widget.store.saved && !_loading)
            PopupMenuButton<VoidCallback>(
              key: const Key('imouMenu'),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                PopupMenuItem(value: () => setState(() => _editing = true), child: const Text('Changer de compte')),
                PopupMenuItem(value: _forget, child: const Text('Oublier ce compte')),
              ],
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final children = [
            if (_loading) const LinearProgressIndicator(color: DashTheme.green),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  key: const Key('imouError'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ];
          if (form) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [...children, _accountForm(context)],
                    ),
                  ),
                ),
              ],
            );
          }
          if (_client == null) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ...children,
                if (!_loading)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(onPressed: _open, child: const Text('Réessayer')),
                  ),
              ],
            );
          }
          if (box.maxWidth < 800) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [...children, _viewer(context), const SizedBox(height: 16), ..._list(context)],
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 340, child: ListView(children: _list(context))),
                const SizedBox(width: 16),
                Expanded(child: ListView(children: [...children, _viewer(context)])),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _accountForm(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Connecter votre compte', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          const SelectableText(
            '1. Ouvrez open.imoulife.com et connectez-vous avec votre compte Imou Life.\n'
            '2. Dans « Control board > App Information », créez une application.\n'
            '3. Copiez ici son App ID et son App Secret.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Clipboard.setData(const ClipboardData(text: 'https://open.imoulife.com')),
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copier l\'adresse du site'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('imouAppId'),
            controller: _appId,
            decoration: const InputDecoration(labelText: 'App ID', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('imouAppSecret'),
            controller: _secret,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'App Secret',
              helperText: 'Enregistré chiffré, avec vos mots de passe.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ImouRegion>(
            initialValue: _region,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Région du compte',
              helperText: 'Si la liste des caméras est vide, essayez une autre région.',
              border: OutlineInputBorder(),
            ),
            items: [for (final r in ImouRegion.values) DropdownMenuItem(value: r, child: Text(r.label))],
            onChanged: (r) => setState(() => _region = r ?? _region),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            children: [
              if (_editing)
                TextButton(onPressed: () => setState(() => _editing = false), child: const Text('Annuler')),
              FilledButton(key: const Key('imouSave'), onPressed: _saveAccount, child: const Text('Connecter')),
            ],
          ),
        ],
      ),
    ),
  );

  List<Widget> _list(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_cameras.isEmpty && !_loading) {
      return const [
        Text('Aucune caméra dans ce compte. Vérifiez la région, et que les caméras sont bien dans Imou Life.'),
      ];
    }
    return [
      for (final cam in _cameras)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            selected: cam == _selected,
            leading: Icon(switch (cam.status) {
              ImouStatus.online => Icons.videocam_outlined,
              ImouStatus.sleep => Icons.bedtime_outlined,
              _ => Icons.videocam_off_outlined,
            }),
            title: Text(cam.name),
            subtitle: Text([if (cam.model.isNotEmpty) cam.model, cam.status.label].join(' · ')),
            trailing: Icon(Icons.photo_camera_outlined, color: scheme.primary),
            enabled: !_snapping,
            onTap: () => _snap(cam),
          ),
        ),
    ];
  }

  Widget _viewer(BuildContext context) {
    final theme = Theme.of(context);
    final cam = _selected;
    final img = _image;
    final at = _takenAt;
    String two(int n) => n.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ColoredBox(
              color: const Color(0xFF1E293B),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (img != null)
                    Image.memory(img, fit: BoxFit.contain, gaplessPlayback: true)
                  else if (!_snapping)
                    const Center(
                      child: Text('Choisissez une caméra pour prendre une photo', style: TextStyle(color: Colors.white70)),
                    ),
                  if (_snapping)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(color: Colors.white),
                            const SizedBox(height: 12),
                            Text(
                              cam?.status == ImouStatus.sleep ? 'Réveil de la caméra...' : 'Photo en cours...',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (cam != null)
          Wrap(
            spacing: 16,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                img == null || at == null
                    ? cam.name
                    : '${cam.name} · photo de ${two(at.hour)}:${two(at.minute)}:${two(at.second)}',
                style: theme.textTheme.titleMedium,
              ),
              FilledButton.icon(
                key: const Key('imouSnap'),
                onPressed: _snapping ? null : () => _snap(cam),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Nouvelle photo'),
              ),
            ],
          ),
        const SizedBox(height: 8),
        Text(
          'Photo à la demande, pas une vidéo : chaque photo réveille la caméra, use un peu sa batterie et compte dans le '
          'quota mensuel de votre compte Imou.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
