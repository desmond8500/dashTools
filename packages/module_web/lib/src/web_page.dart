import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_ie/web_ie.dart';

/// Appareil enregistré qui a une interface web.
typedef WebDevice = ({String name, String detail, Uri url});

/// Appareils des projets, fournis par l'app pour ne pas lier les modules entre eux.
class WebDeviceSource {
  const WebDeviceSource({required this.load, required this.changes, required this.read});
  final Future<void> Function() load;
  final Listenable changes;
  final List<WebDevice> Function() read;
}

/// Adresse à ouvrir, adresses récentes et appareils des projets.
class WebPage extends StatefulWidget {
  const WebPage({super.key, required this.opener, this.devices});

  final WebOpener opener;
  final WebDeviceSource? devices;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  final _address = TextEditingController();
  IeMode _mode = IeMode.ie7;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.devices?.load();
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _submit() {
    final url = IeBrowser.parseAddress(_address.text);
    setState(() => _error = url == null ? 'Adresse invalide (exemple : 192.168.1.64)' : null);
    if (url != null) _open(url, mode: _mode);
  }

  Future<void> _open(Uri url, {IeMode? mode, String name = ''}) async {
    try {
      await widget.opener.open(url, mode: mode, name: name);
      if (mounted) setState(() {});
    } on IeBrowserException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message), backgroundColor: Theme.of(context).colorScheme.error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Navigateur IE')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _addressCard(context),
        const SizedBox(height: 16),
        ResponsiveGrid(
          maxColumns: 2,
          children: [
            _recentCard(context),
            if (widget.devices case final source?)
              ListenableBuilder(listenable: source.changes, builder: (context, _) => _devicesCard(context, source.read())),
          ],
        ),
      ],
    ),
  );

  Widget _card(BuildContext context, String title, List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  Widget _muted(BuildContext context, String text) =>
      Text(text, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant));

  Widget _addressCard(BuildContext context) => _card(context, 'Adresse de l\'appareil', [
    Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        SizedBox(
          width: 380,
          child: TextField(
            key: const Key('webAddress'),
            controller: _address,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(hintText: '192.168.1.64', errorText: _error),
          ),
        ),
        SizedBox(
          width: 230,
          child: DropdownButtonFormField<IeMode>(
            key: const Key('webMode'),
            initialValue: _mode,
            isExpanded: true,
            items: [for (final m in IeMode.values) DropdownMenuItem(value: m, child: Text(m.label))],
            onChanged: (m) => setState(() => _mode = m ?? _mode),
          ),
        ),
        FilledButton.icon(
          key: const Key('webOpen'),
          onPressed: _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(130, 52)),
          icon: const Icon(Icons.open_in_new),
          label: const Text('Ouvrir'),
        ),
      ],
    ),
    const SizedBox(height: 12),
    _muted(
      context,
      'La page s\'ouvre avec le moteur Internet Explorer de Windows, en 32 bits. Si l\'appareil demande un plugin '
      'ActiveX, autorisez-le dans la fenêtre. À garder pour les appareils du réseau local : ce moteur n\'est plus '
      'sûr sur Internet.',
    ),
  ]);

  Widget _recentCard(BuildContext context) {
    final entries = widget.opener.history.entries;
    return _card(context, 'Adresses récentes', [
      if (entries.isEmpty) _muted(context, 'Les adresses ouvertes apparaîtront ici.'),
      for (final v in entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(v.name.isEmpty ? '${v.url}' : v.name, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [if (v.name.isNotEmpty) '${v.url}', v.mode.label].join(' · '),
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => _open(v.url, mode: v.mode),
          trailing: IconButton(
            tooltip: 'Retirer',
            onPressed: () => setState(() => widget.opener.history.remove(v)),
            icon: const Icon(Icons.close, size: 20),
          ),
        ),
    ]);
  }

  Widget _devicesCard(BuildContext context, List<WebDevice> devices) => _card(context, 'Appareils de vos projets', [
    if (devices.isEmpty)
      _muted(context, 'Les appareils enregistrés dans un projet avec une adresse IP apparaîtront ici.'),
    for (final d in devices)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(d.name, overflow: TextOverflow.ellipsis),
        subtitle: Text('${d.detail} · ${d.url}', overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.open_in_new, size: 20),
        onTap: () => _open(d.url, name: d.name),
      ),
  ]);
}
