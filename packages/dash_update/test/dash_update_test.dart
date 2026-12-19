import 'dart:io';

import 'package:dash_update/dash_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> release(String tag, {bool pre = false, bool draft = false, List<String> assets = const []}) => {
  'tag_name': tag,
  'name': 'DashTools $tag',
  'body': 'Notes $tag',
  'html_url': 'https://github.com/desmond8500/dashtools/releases/tag/$tag',
  'published_at': '2026-11-30T10:00:00Z',
  'prerelease': pre,
  'draft': draft,
  'assets': [
    for (final a in assets) {'name': a, 'browser_download_url': 'https://example.com/$a', 'size': 42},
  ],
};

class FakeInstaller extends WindowsUpdateInstaller {
  FakeInstaller({this.accept = true}) : super(executablePath: r'C:\DashTools\dashtools.exe');

  final bool accept;
  bool launched = false;

  @override
  Future<File> download(ReleaseInfo release, {DownloadProgress? onProgress}) async {
    onProgress?.call(21, 42);
    onProgress?.call(42, 42);
    return File('update.zip');
  }

  @override
  Future<bool> launchInstaller(File zip, {int? appPid}) async {
    launched = true;
    return accept;
  }
}

void main() {
  group('AppVersion', () {
    test('analyse et compare', () {
      expect(AppVersion.tryParse('v0.2.0'), const AppVersion(0, 2, 0));
      expect(AppVersion.tryParse('0.3.0+4'), const AppVersion(0, 3, 0));
      expect(AppVersion.tryParse('1.2'), const AppVersion(1, 2, 0));
      expect(AppVersion.tryParse('main'), isNull);
      expect(AppVersion.tryParse('0.10.0')! > AppVersion.tryParse('0.9.9')!, isTrue);
      expect(AppVersion.tryParse('1.0.0')! > AppVersion.tryParse('1.0.0-beta.1')!, isTrue);
      expect(AppVersion.tryParse('1.0.0-beta.2')! > AppVersion.tryParse('1.0.0-beta.1')!, isTrue);
      expect(AppVersion.tryParse('0.2.0')! < AppVersion.tryParse('0.2.1')!, isTrue);
    });
  });

  group('UpdateChecker', () {
    final data = [
      release('v0.1.1', assets: ['DashTools-0.1.1-windows-x64.zip']),
      release('v0.4.0-beta.1', pre: true),
      release('v0.5.0', draft: true),
      release('v0.3.0', assets: ['notes.txt', 'DashTools-0.3.0-windows-x64.zip']),
      release('nightly'),
    ];
    final checker = UpdateChecker(fetch: (_) async => data);

    test('prend la plus haute version publiée, sans brouillon ni pré-version', () async {
      final r = await checker.check(const AppVersion(0, 2, 0));
      expect(r.latest!.tag, 'v0.3.0');
      expect(r.updateAvailable, isTrue);
      expect(r.latest!.windowsAsset!.name, 'DashTools-0.3.0-windows-x64.zip');
      expect((await checker.check(const AppVersion(0, 3, 0))).updateAvailable, isFalse);
    });

    test('pré-versions sur demande', () async {
      final r = await UpdateChecker(
        includePreReleases: true,
        fetch: (_) async => data,
      ).check(const AppVersion(0, 3, 0));
      expect(r.latest!.tag, 'v0.4.0-beta.1');
    });

    test('interroge l\'API du dépôt', () {
      expect(checker.releasesUri.toString(), 'https://api.github.com/repos/desmond8500/dashtools/releases?per_page=20');
    });
  });

  test('script d\'installation Windows', () {
    final installer = WindowsUpdateInstaller(executablePath: r"C:\Users\Jo O'Neil\DashTools\dashtools.exe");
    final script = installer.buildScript(
      zip: File(r'C:\Temp\u\DashTools.zip'),
      appPid: 1234,
      logPath: r'C:\Temp\log.txt',
    );
    expect(script, contains('Wait-Process -Id 1234'));
    expect(script, contains("Expand-Archive -Path \$zip"));
    expect(script, contains(r"$target = 'C:\Users\Jo O''Neil\DashTools'"));
    expect(script, contains("Join-Path \$target 'dashtools.exe'"));
    expect(script, contains('Start-Process -FilePath \$exe'));
  });

  test('exe portable : choix du fichier et script de remplacement', () {
    final r = ReleaseInfo.fromJson(
      release('v0.4.0', assets: ['DashTools-0.4.0-windows-x64.zip', 'DashTools-0.4.0-windows-x64.exe']),
    )!;
    expect(r.windowsAsset!.name, 'DashTools-0.4.0-windows-x64.zip');
    expect(r.windowsPortableAsset!.name, 'DashTools-0.4.0-windows-x64.exe');

    final dossier = WindowsUpdateInstaller(executablePath: r'C:\DashTools\dashtools.exe', portable: false);
    expect(dossier.assetFor(r)!.name, endsWith('.zip'));

    final portable = WindowsUpdateInstaller(executablePath: r"C:\Users\Jo O'Neil\Bureau\DashTools.exe", portable: true);
    expect(portable.assetFor(r)!.name, endsWith('.exe'));
    final script = portable.buildPortableScript(
      newExe: File(r'C:\Temp\u\DashTools-0.4.0-windows-x64.exe'),
      appPid: 77,
      logPath: r'C:\Temp\log.txt',
    );
    expect(script, contains('Wait-Process -Id 77'));
    expect(script, contains(r"$exe = 'C:\Users\Jo O''Neil\Bureau\DashTools.exe'"));
    expect(script, contains(r"$new = 'C:\Temp\u\DashTools-0.4.0-windows-x64.exe'"));
    expect(script, contains('Copy-Item -Path \$new -Destination \$exe -Force'));
    expect(script, isNot(contains('Expand-Archive')));

    // Release sans exe portable : pas de fichier pour une installation portable.
    final ancienne = ReleaseInfo.fromJson(release('v0.3.0', assets: ['DashTools-0.3.0-windows-x64.zip']))!;
    expect(portable.assetFor(ancienne), isNull);
    expect(ancienne.windowsPortableAsset, isNull);
  });

  test('détection de l\'exe portable par sa taille', () async {
    final dir = await Directory.systemTemp.createTemp('dash_portable');
    addTearDown(() => dir.delete(recursive: true));
    final petit = File('${dir.path}/dashtools.exe')..writeAsBytesSync(List.filled(1024, 0));
    expect(WindowsUpdateInstaller(executablePath: petit.path).isPortable, isFalse);
    final gros = File('${dir.path}/DashTools.exe')
      ..writeAsBytesSync(List.filled(WindowsUpdateInstaller.portableMinSize + 1, 0));
    expect(WindowsUpdateInstaller(executablePath: gros.path).isPortable, isTrue);
  });

  group('UpdateController', () {
    UpdateController controller({FakeInstaller? installer, required void Function() onExit}) => UpdateController(
      checker: UpdateChecker(
        fetch: (_) async => [
          release('v0.3.0', assets: ['DashTools-0.3.0-windows-x64.zip']),
        ],
      ),
      installer: installer,
      currentVersion: () async => '0.2.0',
      canInstall: true,
      exitApp: onExit,
    );

    test('vérifie, télécharge, lance l\'installation puis ferme l\'app', () async {
      var exited = false;
      final installer = FakeInstaller();
      final c = controller(installer: installer, onExit: () => exited = true);
      await c.check();
      expect(c.status, UpdateStatus.available);
      expect(c.updateAvailable, isTrue);
      await c.install();
      expect(c.progress, 1);
      expect(installer.launched, isTrue);
      expect(exited, isTrue);
    });

    test('UAC refusée : pas de fermeture', () async {
      var exited = false;
      final c = controller(installer: FakeInstaller(accept: false), onExit: () => exited = true);
      await c.check();
      await c.install();
      expect(c.status, UpdateStatus.error);
      expect(exited, isFalse);
    });

    test('erreur réseau', () async {
      final c = UpdateController(
        checker: UpdateChecker(fetch: (_) async => throw const SocketException('down')),
        currentVersion: () async => '0.2.0',
      );
      await c.check();
      expect(c.status, UpdateStatus.error);
      expect(c.error, contains('pas de connexion'));
    });
  });

  testWidgets('bannière de nouvelle version', (tester) async {
    final c = UpdateController(
      checker: UpdateChecker(
        fetch: (_) async => [
          release('v0.3.0', assets: ['DashTools-0.3.0-windows-x64.zip']),
        ],
      ),
      currentVersion: () async => '0.2.0',
      canInstall: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: UpdateBanner(
          controller: c,
          checkOnStart: false,
          child: const Scaffold(body: Text('Accueil')),
        ),
      ),
    );
    expect(find.textContaining('est disponible'), findsNothing);
    await tester.runAsync(c.check);
    await tester.pump();
    expect(find.text('DashTools 0.3.0 est disponible (version actuelle : 0.2.0).'), findsOneWidget);
    await tester.tap(find.text('Mettre à jour'));
    await tester.pumpAndSettle();
    expect(find.text('Installer la version 0.3.0'), findsOneWidget);
    expect(find.text('Notes de DashTools v0.3.0'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plus tard'));
    await tester.pump();
    expect(find.textContaining('est disponible'), findsNothing);
  });
}
