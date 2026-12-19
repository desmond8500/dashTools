@TestOn('windows')
library;

import 'dart:io';

import 'package:dash_update/dash_update.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sur un vrai Windows (CI) : le script d'installation généré est du PowerShell valide.
void main() {
  test('le script d\'installation se parse sans erreur', () async {
    final dir = await Directory.systemTemp.createTemp('dash_update');
    final installer = WindowsUpdateInstaller(executablePath: r"C:\Program Files\Dash Tools\dashtools.exe");
    final script = File('${dir.path}\\installer.ps1')
      ..writeAsStringSync(
        installer.buildScript(zip: File('${dir.path}\\u.zip'), appPid: 1, logPath: '${dir.path}\\log.txt'),
      );
    final check =
        "\$e = \$null; [void][System.Management.Automation.Language.Parser]::ParseFile('${script.path}', [ref]\$null, [ref]\$e); "
        "if (\$e.Count) { \$e | ForEach-Object { \$_.Message }; exit 1 }";
    final r = await Process.run('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', check]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    expect(WindowsUpdateInstaller.encodeCommand('ok'), 'bwBrAA==');

    final portable = File('${dir.path}\\portable.ps1')
      ..writeAsStringSync(
        WindowsUpdateInstaller(
          executablePath: r"C:\Users\Jo O'Neil\DashTools.exe",
          portable: true,
        ).buildPortableScript(newExe: File('${dir.path}\\n.exe'), appPid: 1, logPath: '${dir.path}\\log.txt'),
      );
    final r2 = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      check.replaceAll(script.path, portable.path),
    ]);
    expect(r2.exitCode, 0, reason: '${r2.stdout}${r2.stderr}');
  });
}
