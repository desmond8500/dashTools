import 'backend.dart';
import 'ipv4.dart';
import 'models.dart';

/// Linux : NetworkManager via `nmcli`. Droits gérés par polkit, avec repli sur `pkexec`.
class LinuxNetBackend extends NetBackend {
  const LinuxNetBackend({this.runner = const SystemCommandRunner()});

  final CommandRunner runner;

  @override
  String get toolName => 'nmcli';

  @override
  String get elevationHint => 'NetworkManager peut demander votre mot de passe (polkit) pour modifier une carte.';

  @override
  Future<bool> isElevated() async => (await runner.run('id', ['-u'])).stdout.trim() == '0';

  /// Découpe une ligne `nmcli -t -e yes` (séparateur `:`, échappement `\`).
  static List<String> splitTerse(String line) {
    final out = <String>[];
    final b = StringBuffer();
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == r'\' && i + 1 < line.length) {
        b.write(line[++i]);
      } else if (ch == ':') {
        out.add(b.toString());
        b.clear();
      } else {
        b.write(ch);
      }
    }
    out.add(b.toString());
    return out;
  }

  /// Champs `nom:valeur` d'un `nmcli -t -e yes ... show` (les champs `[n]` sont regroupés).
  static Map<String, List<String>> parseFields(String out) {
    final m = <String, List<String>>{};
    for (final line in out.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = splitTerse(line);
      final key = parts.first.replaceAll(RegExp(r'\[\d+\]$'), '');
      final value = parts.skip(1).join(':').trim();
      (m[key] ??= []).add(value);
    }
    return m;
  }

  static String? _one(Map<String, List<String>> m, String k) {
    final v = m[k]?.firstOrNull;
    return v == null || v.isEmpty || v == '--' ? null : v;
  }

  Future<CommandResult> _nmcli(List<String> args) => runner.run('nmcli', args);

  @override
  Future<List<NetAdapter>> listAdapters() async {
    final st = await _nmcli(['-t', '-e', 'yes', '-f', 'DEVICE,TYPE,STATE,CONNECTION,CON-UUID', 'device', 'status']);
    if (!st.ok) {
      throw NetConfigException(
        st.exitCode == 127 ? 'nmcli introuvable : NetworkManager est requis' : 'Lecture des cartes réseau impossible',
        details: st.output,
      );
    }
    final out = <NetAdapter>[];
    for (final line in st.stdout.split('\n')) {
      if (line.trim().isEmpty) continue;
      final f = splitTerse(line);
      if (f.length < 5) continue;
      final [dev, type, state, conn, uuid, ...] = f;
      final kind = switch (type) {
        'ethernet' => AdapterKind.ethernet,
        'wifi' => AdapterKind.wifi,
        _ => null,
      };
      if (kind == null) continue;
      final d = parseFields(
        (await _nmcli([
          '-t',
          '-e',
          'yes',
          '-f',
          'GENERAL.HWADDR,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS',
          'device',
          'show',
          dev,
        ])).stdout,
      );
      Map<String, List<String>> c = const {};
      if (uuid.isNotEmpty) {
        c = parseFields(
          (await _nmcli([
            '-t', '-e', 'yes', '-f', //
            'ipv4.method,ipv4.ignore-auto-dns,ipv4.addresses,ipv4.gateway,ipv4.dns',
            'connection', 'show', uuid,
          ])).stdout,
        );
      }
      final method = _one(c, 'ipv4.method') ?? 'auto';
      final dhcp = method == 'auto';
      List<IpAddress> parseAddrs(List<String>? l) => [
        for (final raw in l ?? const <String>[])
          for (final a in raw.split(','))
            if (a.trim().contains('/'))
              IpAddress(a.trim().split('/').first, int.tryParse(a.trim().split('/').last) ?? 24),
      ];
      var addrs = parseAddrs(d['IP4.ADDRESS']);
      if (addrs.isEmpty && !dhcp) addrs = parseAddrs(c['ipv4.addresses']);
      List<String> dnsList(List<String>? l) => [
        for (final raw in l ?? const <String>[])
          for (final s in raw.split(RegExp(r'[,\s]+')))
            if (Ipv4.isValid(s)) s,
      ];
      final manualDns = dnsList(c['ipv4.dns']);
      out.add(
        NetAdapter(
          id: uuid.isNotEmpty ? uuid : 'dev:$dev',
          name: dev,
          description: conn.isEmpty ? null : 'Profil « $conn »',
          mac: _one(d, 'GENERAL.HWADDR'),
          kind: kind,
          connected: state == 'connected',
          dhcp: dhcp,
          dnsAuto: _one(c, 'ipv4.ignore-auto-dns') != 'yes',
          addresses: addrs,
          gateway: _one(d, 'IP4.GATEWAY') ?? _one(c, 'ipv4.gateway'),
          dns: dhcp ? dnsList(d['IP4.DNS']) : (manualDns.isNotEmpty ? manualDns : dnsList(d['IP4.DNS'])),
          configurable: uuid.isNotEmpty || kind == AdapterKind.ethernet,
          note: uuid.isEmpty
              ? (kind == AdapterKind.ethernet
                    ? 'Aucun profil NetworkManager : il sera créé à l\'application'
                    : 'Aucun profil NetworkManager (connectez-vous d\'abord au Wi-Fi)')
              : null,
        ),
      );
    }
    out.sort((a, b) => a.connected != b.connected ? (a.connected ? -1 : 1) : a.name.compareTo(b.name));
    return out;
  }

  /// Commandes `nmcli` à exécuter. Chaque entrée : (fatal, args).
  static List<(bool, List<String>)> nmcliSteps(NetAdapter adapter, IpSettings raw) {
    final s = raw.normalized();
    final props = <String>[
      'ipv4.method', s.dhcp ? 'auto' : 'manual', //
      'ipv4.addresses', s.dhcp ? '' : '${s.ip}/${s.prefix}',
      'ipv4.gateway', s.gateway ?? '',
      'ipv4.dns', s.effectiveDnsAuto ? '' : s.dns.join(','),
      'ipv4.ignore-auto-dns', s.effectiveDnsAuto ? 'no' : 'yes',
    ];
    if (adapter.id.startsWith('dev:')) {
      final dev = adapter.id.substring(4);
      final name = 'DashTools $dev';
      return [
        (true, ['connection', 'add', 'type', 'ethernet', 'ifname', dev, 'con-name', name, ...props]),
        (false, ['connection', 'up', name]),
      ];
    }
    return [
      (true, ['connection', 'modify', adapter.id, ...props]),
      (false, ['connection', 'up', adapter.id]),
    ];
  }

  static bool _denied(CommandResult r) =>
      RegExp(r'not authori[sz]ed|insufficient privileges|permission denied', caseSensitive: false).hasMatch(r.output);

  @override
  Future<String> apply(NetAdapter adapter, IpSettings settings) async {
    final problems = settings.validate();
    if (problems.isNotEmpty) throw NetConfigException(problems.join('\n'));
    if (!adapter.configurable) throw NetConfigException(adapter.note ?? 'Carte non configurable');
    final log = StringBuffer();
    var usePkexec = false;
    for (final (fatal, args) in nmcliSteps(adapter, settings)) {
      var r = usePkexec ? await runner.run('pkexec', ['nmcli', ...args]) : await _nmcli(args);
      if (!usePkexec && _denied(r)) {
        usePkexec = true;
        r = await runner.run('pkexec', ['nmcli', ...args]);
      }
      log.writeln('> ${usePkexec ? 'pkexec ' : ''}nmcli ${args.join(' ')}');
      if (r.output.isNotEmpty) log.writeln(r.output);
      if (usePkexec && (r.exitCode == 126 || r.exitCode == 127) && fatal) {
        throw NetConfigException(
          'Modification annulée : l\'autorisation administrateur a été refusée',
          details: log.toString(),
          cancelled: true,
        );
      }
      if (!r.ok && fatal) throw NetConfigException('nmcli a refusé la configuration', details: log.toString());
    }
    return log.toString().trim();
  }
}
