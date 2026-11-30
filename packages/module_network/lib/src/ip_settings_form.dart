import 'package:material_ui/material_ui.dart';
import 'package:net_config/net_config.dart';

/// Valeurs saisies dans un [IpSettingsForm].
class IpSettingsFormController extends ChangeNotifier {
  IpSettingsFormController([IpSettings initial = const IpSettings.dhcp()]) {
    load(initial);
  }

  final ip = TextEditingController();
  final mask = TextEditingController();
  final gateway = TextEditingController();
  final dns1 = TextEditingController();
  final dns2 = TextEditingController();
  bool dhcp = true;
  bool dnsAuto = true;

  void load(IpSettings s) {
    dhcp = s.dhcp;
    dnsAuto = s.effectiveDnsAuto;
    // On garde les valeurs statiques saisies si le profil est en DHCP.
    if (!s.dhcp || s.ip != null) {
      ip.text = s.ip ?? '';
      mask.text = s.mask ?? '';
      gateway.text = s.gateway ?? '';
    }
    dns1.text = s.dns.elementAtOrNull(0) ?? '';
    dns2.text = s.dns.elementAtOrNull(1) ?? '';
    notifyListeners();
  }

  void set({bool? dhcp, bool? dnsAuto}) {
    if (dhcp != null) this.dhcp = dhcp;
    if (dnsAuto != null) this.dnsAuto = dnsAuto;
    notifyListeners();
  }

  IpSettings get value => IpSettings(
    dhcp: dhcp,
    ip: ip.text.trim(),
    mask: mask.text.trim(),
    gateway: gateway.text.trim(),
    dnsAuto: dhcp && dnsAuto,
    dns: [dns1.text, dns2.text],
  ).normalized();

  @override
  void dispose() {
    for (final c in [ip, mask, gateway, dns1, dns2]) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Saisie DHCP / statique, IP, masque, passerelle, DNS.
class IpSettingsForm extends StatelessWidget {
  const IpSettingsForm({super.key, required this.controller});
  final IpSettingsFormController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            key: const Key('mode'),
            segments: const [
              ButtonSegment(value: true, label: Text('DHCP (automatique)'), icon: Icon(Icons.autorenew)),
              ButtonSegment(value: false, label: Text('IP statique'), icon: Icon(Icons.edit_location_alt_outlined)),
            ],
            selected: {c.dhcp},
            onSelectionChanged: (s) => c.set(dhcp: s.first),
          ),
          const SizedBox(height: 16),
          if (!c.dhcp) ...[
            _field(c.ip, 'Adresse IP', '192.168.1.10', key: const Key('ip')),
            _field(
              c.mask,
              'Masque de sous-réseau',
              '255.255.255.0 ou /24',
              key: const Key('mask'),
              onTapEmpty: () => c.mask.text = '255.255.255.0',
            ),
            _field(c.gateway, 'Passerelle (facultatif)', '192.168.1.1', key: const Key('gateway')),
          ],
          if (c.dhcp)
            SwitchListTile(
              key: const Key('dnsAuto'),
              contentPadding: EdgeInsets.zero,
              title: const Text('DNS automatique'),
              subtitle: const Text('Serveurs DNS fournis par le DHCP'),
              value: c.dnsAuto,
              onChanged: (v) => c.set(dnsAuto: v),
            ),
          if (!c.dhcp || !c.dnsAuto) ...[
            _field(c.dns1, 'DNS principal', '8.8.8.8', key: const Key('dns1')),
            _field(c.dns2, 'DNS secondaire', '1.1.1.1', key: const Key('dns2')),
          ],
        ],
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String label, String hint, {Key? key, VoidCallback? onTapEmpty}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key,
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
      onTap: onTapEmpty == null ? null : () => ctrl.text.isEmpty ? onTapEmpty() : null,
    ),
  );
}
