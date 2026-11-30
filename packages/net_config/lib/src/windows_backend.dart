import 'dart:convert';
import 'dart:io';

import 'backend.dart';
import 'models.dart';

/// Windows : lecture via PowerShell (Get-NetAdapter...), écriture via `netsh`.
///
/// Sans droits admin, le script de modification est relancé élevé via
/// `Start-Process -Verb RunAs` : Windows affiche la demande UAC.
class WindowsNetBackend extends NetBackend {
  WindowsNetBackend({this.runner = const SystemCommandRunner(), Directory? tempDir})
    : tempDir = tempDir ?? Directory.systemTemp;

  final CommandRunner runner;
  final Directory tempDir;

  static const _ps = 'powershell.exe';
  static const _psArgs = ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass'];

  /// Code renvoyé quand l'utilisateur refuse l'UAC (ERROR_CANCELLED).
  static const uacCancelledCode = 1223;

  @override
  String get toolName => 'netsh';

  @override
  String get elevationHint =>
      'L\'application ne tourne pas en administrateur : Windows demandera une confirmation (UAC) '
      'à chaque modification. Relancez-la en administrateur pour éviter ces demandes.';

  @override
  Future<bool> isElevated() async => (await runner.run('net', ['session'])).ok;

  @override
  Future<bool>? relaunchElevated() async {
    final exe = _quote(Platform.resolvedExecutable);
    final r = await runner.run(_ps, [..._psArgs, '-Command', 'Start-Process -FilePath $exe -Verb RunAs']);
    return r.ok;
  }

  /// Encode un script pour `-EncodedCommand` (UTF-16LE, base64).
  static String encode(String script) {
    final units = script.codeUnits;
    final bytes = <int>[];
    for (final u in units) {
      bytes
        ..add(u & 0xFF)
        ..add(u >> 8);
    }
    return base64.encode(bytes);
  }

  static String decode(String b64) {
    final bytes = base64.decode(b64);
    return String.fromCharCodes([for (var i = 0; i + 1 < bytes.length; i += 2) bytes[i] | (bytes[i + 1] << 8)]);
  }

  static String _quote(String s) => "'${s.replaceAll("'", "''")}'";

  static const listScript = r'''
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$out = foreach ($a in Get-NetAdapter) {
  $ipi = Get-NetIPInterface -InterfaceIndex $a.ifIndex -AddressFamily IPv4
  $ips = @(Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 | ForEach-Object { @{ ip = $_.IPAddress; prefix = [int]$_.PrefixLength } })
  $gw = @(Get-NetRoute -InterfaceIndex $a.ifIndex -DestinationPrefix '0.0.0.0/0' | ForEach-Object { $_.NextHop })
  $dns = @((Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4).ServerAddresses)
  $ns = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)").NameServer
  [pscustomobject]@{
    name = $a.Name; description = $a.InterfaceDescription; index = [int]$a.ifIndex; mac = $a.MacAddress
    status = "$($a.Status)"; media = "$($a.PhysicalMediaType)"; hardware = [bool]$a.HardwareInterface
    hasIpv4 = [bool]$ipi; dhcp = ("$($ipi.Dhcp)" -eq 'Enabled'); addresses = $ips; gateways = $gw
    dns = $dns; dnsStatic = -not [string]::IsNullOrWhiteSpace($ns)
  }
}
ConvertTo-Json -InputObject @($out) -Depth 4 -Compress
''';

  @override
  Future<List<NetAdapter>> listAdapters() async {
    final r = await runner.run(_ps, [..._psArgs, '-EncodedCommand', encode(listScript)]);
    if (!r.ok) throw NetConfigException('Lecture des cartes réseau impossible', details: r.output);
    return parseAdapters(r.stdout);
  }

  static List<String> _strings(Object? v) => switch (v) {
    null => const [],
    final List<Object?> l => [
      for (final e in l)
        if (e != null && '$e'.isNotEmpty) '$e',
    ],
    _ => ['$v'],
  };

  static List<NetAdapter> parseAdapters(String json) {
    final s = json.trim();
    if (s.isEmpty) return const [];
    final decoded = jsonDecode(s);
    final list = decoded is List ? decoded : [decoded];
    final out = <NetAdapter>[];
    for (final raw in list.whereType<Map<String, Object?>>()) {
      final status = raw['status'] as String? ?? '';
      final media = (raw['media'] as String? ?? '').toLowerCase();
      final desc = raw['description'] as String?;
      final kind = media.contains('802.11') || (desc ?? '').toLowerCase().contains('wi-fi')
          ? AdapterKind.wifi
          : media.contains('802.3')
          ? AdapterKind.ethernet
          : AdapterKind.other;
      final addrRaw = raw['addresses'];
      final addrs = <IpAddress>[
        for (final a in (addrRaw is List ? addrRaw : [?addrRaw]).whereType<Map<String, Object?>>())
          if (a['ip'] is String) IpAddress(a['ip'] as String, (a['prefix'] as num?)?.toInt() ?? 24),
      ];
      final gateways = _strings(raw['gateways']).where((g) => g != '0.0.0.0').toList();
      final dhcp = raw['dhcp'] == true;
      out.add(
        NetAdapter(
          id: '${raw['index']}',
          name: raw['name'] as String? ?? 'Carte ${raw['index']}',
          description: desc,
          mac: (raw['mac'] as String?)?.replaceAll('-', ':'),
          kind: kind,
          connected: status == 'Up',
          dhcp: dhcp,
          dnsAuto: raw['dnsStatic'] != true,
          addresses: addrs,
          gateway: gateways.isEmpty ? null : gateways.first,
          dns: _strings(raw['dns']),
          configurable: raw['hasIpv4'] != false,
          note: switch (status) {
            'Disabled' => 'Carte désactivée dans Windows',
            _ when raw['hasIpv4'] == false => 'IPv4 désactivé sur cette carte',
            _ => null,
          },
        ),
      );
    }
    // Cartes connectées puis physiques en premier.
    out.sort((a, b) {
      if (a.connected != b.connected) return a.connected ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return out;
  }

  /// Arguments `netsh` à exécuter, dans l'ordre. Chaque entrée : (fatal, args).
  static List<(bool, List<String>)> netshSteps(NetAdapter adapter, IpSettings raw) {
    final s = raw.normalized();
    final name = 'name=${adapter.id}';
    final steps = <(bool, List<String>)>[];
    if (s.dhcp) {
      // netsh échoue si le DHCP est déjà actif : on ne le demande qu'en cas de changement.
      if (!adapter.dhcp) steps.add((true, ['interface', 'ipv4', 'set', 'address', name, 'source=dhcp']));
    } else {
      steps.add((
        true,
        [
          'interface', 'ipv4', 'set', 'address', name, 'source=static', //
          'address=${s.ip}', 'mask=${s.mask}', 'gateway=${s.gateway ?? 'none'}',
        ],
      ));
    }
    if (s.effectiveDnsAuto) {
      steps.add((false, ['interface', 'ipv4', 'set', 'dnsservers', name, 'source=dhcp']));
    } else if (s.dns.isEmpty) {
      steps.add((true, ['interface', 'ipv4', 'set', 'dnsservers', name, 'source=static', 'address=none']));
    } else {
      for (final (i, d) in s.dns.indexed) {
        steps.add((
          true,
          i == 0
              ? [
                  'interface',
                  'ipv4',
                  'set',
                  'dnsservers',
                  name,
                  'source=static',
                  'address=$d',
                  'register=primary',
                  'validate=no',
                ]
              : ['interface', 'ipv4', 'add', 'dnsservers', name, 'address=$d', 'index=${i + 1}', 'validate=no'],
        ));
      }
    }
    return steps;
  }

  static const _applyHeader = r'''
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$log = New-Object System.Collections.Generic.List[string]
$ok = $true
function Step([bool]$fatal, [string[]]$a) {
  if (-not $script:ok) { return }
  $o = (& netsh.exe @a 2>&1 | Out-String).Trim()
  $line = '> netsh ' + ($a -join ' ')
  if ($o) { $line += "`r`n" + $o }
  $log.Add($line) | Out-Null
  if ($LASTEXITCODE -ne 0 -and $fatal) { $script:ok = $false }
}
''';

  /// Script PowerShell qui exécute les étapes et écrit `{ok, log}` dans [resultPath].
  static String applyScript(List<(bool, List<String>)> steps, String resultPath) {
    final b = StringBuffer()..write(_applyHeader);
    for (final (fatal, args) in steps) {
      b.writeln('Step \$${fatal ? 'true' : 'false'} @(${args.map(_quote).join(',')})');
    }
    b
      ..writeln(r'@{ ok = $ok; log = ($log -join "`r`n") } | ConvertTo-Json -Compress |')
      ..writeln('  Set-Content -LiteralPath ${_quote(resultPath)} -Encoding UTF8')
      ..writeln(r'if ($ok) { exit 0 } else { exit 1 }');
    return b.toString();
  }

  /// Commande qui lance [script] élevé et attend sa fin.
  static String elevatedLauncher(String script) {
    final args = [..._psArgs, '-WindowStyle', 'Hidden', '-EncodedCommand', encode(script)].map(_quote).join(',');
    return 'try { \$p = Start-Process -FilePath powershell.exe -Verb RunAs -Wait -PassThru -WindowStyle Hidden '
        '-ArgumentList @($args); exit \$p.ExitCode } '
        'catch { Write-Output \$_.Exception.Message; exit $uacCancelledCode }';
  }

  @override
  Future<String> apply(NetAdapter adapter, IpSettings settings) async {
    final problems = settings.validate();
    if (problems.isNotEmpty) throw NetConfigException(problems.join('\n'));
    final steps = netshSteps(adapter, settings);
    if (steps.isEmpty) return 'Rien à modifier';
    final result = File(
      '${tempDir.path}${Platform.pathSeparator}dashtools_net_${DateTime.now().microsecondsSinceEpoch}.json',
    );
    final script = applyScript(steps, result.path);
    try {
      final elevated = await isElevated();
      final r = elevated
          ? await runner.run(_ps, [..._psArgs, '-EncodedCommand', encode(script)])
          : await runner.run(_ps, [..._psArgs, '-Command', elevatedLauncher(script)]);
      if (!elevated && r.exitCode == uacCancelledCode && !result.existsSync()) {
        throw NetConfigException(
          'Modification annulée : l\'autorisation administrateur a été refusée',
          details: r.output,
          cancelled: true,
        );
      }
      if (!result.existsSync()) {
        throw NetConfigException('Le script de configuration n\'a pas abouti', details: r.output);
      }
      var text = await result.readAsString();
      if (text.startsWith('﻿')) text = text.substring(1);
      final j = jsonDecode(text) as Map<String, Object?>;
      final log = j['log'] as String? ?? '';
      if (j['ok'] != true) throw NetConfigException('netsh a refusé la configuration', details: log);
      return log;
    } finally {
      if (result.existsSync()) result.deleteSync();
    }
  }
}
