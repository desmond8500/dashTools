@TestOn('windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:net_config/net_config.dart';
import 'package:test/test.dart';

/// Vérifications sur un vrai Windows (job CI windows-latest), sans rien modifier.
void main() {
  test('lecture réelle des cartes réseau', () async {
    final adapters = await WindowsNetBackend().listAdapters();
    expect(adapters, isNotEmpty);
    for (final a in adapters) {
      expect(int.tryParse(a.id), isNotNull, reason: a.name);
    }
    // ignore: avoid_print
    print(adapters.join('\n'));
  });

  test('détection des droits admin', () async {
    expect(await WindowsNetBackend().isElevated(), isA<bool>());
  });

  test('les scripts générés sont du PowerShell valide', () async {
    const adapter = NetAdapter(id: '12', name: 'Ethernet', dhcp: false);
    final scripts = {
      'liste': WindowsNetBackend.listScript,
      'statique': WindowsNetBackend.applyScript(
        WindowsNetBackend.netshSteps(
          adapter,
          const IpSettings(
            dhcp: false,
            ip: '10.0.0.2',
            mask: '255.0.0.0',
            gateway: '10.0.0.1',
            dns: ['10.0.0.1', '8.8.8.8'],
          ),
        ),
        r"C:\Users\O'Brien\AppData\Local\Temp\r.json",
      ),
      'dhcp': WindowsNetBackend.applyScript(
        WindowsNetBackend.netshSteps(adapter, const IpSettings.dhcp()),
        r'C:\Temp\r.json',
      ),
    };
    scripts['lanceur'] = WindowsNetBackend.elevatedLauncher(scripts['dhcp']!);
    for (final MapEntry(:key, :value) in scripts.entries) {
      final check =
          '\$e = \$null; [void][System.Management.Automation.Language.Parser]::ParseInput('
          '[Text.Encoding]::Unicode.GetString([Convert]::FromBase64String(\'${WindowsNetBackend.encode(value)}\')),'
          ' [ref]\$null, [ref]\$e); \$e.Count';
      final r = await Process.run('powershell.exe', ['-NoProfile', '-Command', check], stdoutEncoding: utf8);
      expect(r.stdout.toString().trim(), '0', reason: '$key :\n$value\n${r.stderr}');
    }
  });
}
