import 'backend.dart';
import 'ipv4.dart';
import 'models.dart';

/// macOS : `networksetup`, élevé via `osascript ... with administrator privileges`.
class MacNetBackend extends NetBackend {
  const MacNetBackend({this.runner = const SystemCommandRunner()});

  final CommandRunner runner;
  static const _ns = '/usr/sbin/networksetup';

  @override
  String get toolName => 'networksetup';

  @override
  String get elevationHint => 'macOS demandera le mot de passe administrateur à chaque modification.';

  @override
  Future<bool> isElevated() async => (await runner.run('id', ['-u'])).stdout.trim() == '0';

  /// (service, device, désactivé) depuis `-listnetworkserviceorder`.
  static List<(String, String?, bool)> parseServiceOrder(String out) {
    final res = <(String, String?, bool)>[];
    final lines = out.split('\n');
    final head = RegExp(r'^\((\d+|\*)\)\s*(\*?)\s*(.+)$');
    final hw = RegExp(r'Device:\s*([^)\s]+)');
    for (var i = 0; i < lines.length; i++) {
      final m = head.firstMatch(lines[i].trim());
      if (m == null) continue;
      final disabled = m.group(1) == '*' || m.group(2) == '*';
      final next = i + 1 < lines.length ? hw.firstMatch(lines[i + 1]) : null;
      res.add((m.group(3)!.trim(), next?.group(1), disabled));
    }
    return res;
  }

  static Map<String, String> parseInfo(String out) => {
    for (final l in out.split('\n'))
      if (l.contains(':')) l.substring(0, l.indexOf(':')).trim(): l.substring(l.indexOf(':') + 1).trim(),
  };

  @override
  Future<List<NetAdapter>> listAdapters() async {
    final order = await runner.run(_ns, ['-listnetworkserviceorder']);
    if (!order.ok) throw NetConfigException('Lecture des services réseau impossible', details: order.output);
    final out = <NetAdapter>[];
    for (final (service, device, disabled) in parseServiceOrder(order.stdout)) {
      final infoOut = (await runner.run(_ns, ['-getinfo', service])).stdout;
      final info = parseInfo(infoOut);
      final dnsOut = (await runner.run(_ns, ['-getdnsservers', service])).stdout;
      final dns = [
        for (final l in dnsOut.split('\n'))
          if (Ipv4.isValid(l.trim())) l.trim(),
      ];
      final ip = info['IP address'];
      final mask = info['Subnet mask'];
      final hasIp = ip != null && Ipv4.isValid(ip);
      final lower = service.toLowerCase();
      out.add(
        NetAdapter(
          id: service,
          name: service,
          description: device,
          mac: info['Ethernet Address'] ?? info['Wi-Fi ID'],
          kind: lower.contains('wi-fi') || lower.contains('airport')
              ? AdapterKind.wifi
              : lower.contains('ethernet') || lower.contains('lan')
              ? AdapterKind.ethernet
              : AdapterKind.other,
          connected: hasIp && !disabled,
          dhcp: infoOut.contains('DHCP Configuration'),
          dnsAuto: dns.isEmpty,
          addresses: hasIp ? [IpAddress(ip, Ipv4.maskToPrefix(mask ?? '') ?? 24)] : const [],
          gateway: Ipv4.isValid(info['Router'] ?? '') ? info['Router'] : null,
          dns: dns,
          note: disabled ? 'Service désactivé' : null,
        ),
      );
    }
    return out;
  }

  static List<List<String>> commands(NetAdapter adapter, IpSettings raw) {
    final s = raw.normalized();
    final svc = adapter.id;
    return [
      if (s.dhcp) [_ns, '-setdhcp', svc] else [_ns, '-setmanual', svc, s.ip!, s.mask!, ?s.gateway],
      [
        _ns,
        '-setdnsservers',
        svc,
        ...(s.effectiveDnsAuto || s.dns.isEmpty ? ['Empty'] : s.dns),
      ],
    ];
  }

  static String _sh(String s) => "'${s.replaceAll("'", r"'\''")}'";

  /// Script AppleScript qui exécute les commandes avec les droits admin.
  static String appleScript(List<List<String>> cmds) {
    final shell = cmds.map((c) => c.map(_sh).join(' ')).join(' && ');
    final escaped = shell.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    return 'do shell script "$escaped" with administrator privileges';
  }

  @override
  Future<String> apply(NetAdapter adapter, IpSettings settings) async {
    final problems = settings.validate();
    if (problems.isNotEmpty) throw NetConfigException(problems.join('\n'));
    final cmds = commands(adapter, settings);
    final log = cmds.map((c) => '> ${c.join(' ')}').join('\n');
    final r = await runner.run('osascript', ['-e', appleScript(cmds)]);
    if (r.output.contains('-128')) {
      throw NetConfigException(
        'Modification annulée : l\'autorisation administrateur a été refusée',
        details: log,
        cancelled: true,
      );
    }
    if (!r.ok) throw NetConfigException('networksetup a refusé la configuration', details: '$log\n${r.output}');
    return [log, if (r.output.isNotEmpty) r.output].join('\n');
  }
}
