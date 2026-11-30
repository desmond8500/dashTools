import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'release.dart';

/// Avancement d'un téléchargement : `received` / `total` octets (`total` = 0 si inconnu).
typedef DownloadProgress = void Function(int received, int total);

/// Lance une commande (remplaçable dans les tests).
typedef ProcessLauncher = Future<ProcessResult> Function(String exe, List<String> args);

/// Installe une release Windows à la place de l'application en cours.
///
/// 1. télécharge le zip de la release dans un dossier temporaire ;
/// 2. écrit un script PowerShell qui attend la fermeture de DashTools,
///    décompresse le zip par-dessus le dossier d'installation puis relance l'app ;
/// 3. lance ce script, élevé (UAC) si le dossier n'est pas modifiable, puis
///    l'application se ferme.
class WindowsUpdateInstaller {
  WindowsUpdateInstaller({
    String? executablePath,
    Directory? tempDir,
    ProcessLauncher? launcher,
    HttpClient Function()? httpClient,
  }) : executablePath = executablePath ?? Platform.resolvedExecutable,
       tempDir = tempDir ?? Directory.systemTemp,
       _launch = launcher ?? Process.run,
       _httpClient = httpClient ?? HttpClient.new;

  final String executablePath;
  final Directory tempDir;
  final ProcessLauncher _launch;
  final HttpClient Function() _httpClient;

  static bool get isSupported => Platform.isWindows;

  /// Dossier de l'exécutable (séparateurs `\\` ou `/`).
  Directory get installDir => Directory(
    executablePath.substring(0, executablePath.lastIndexOf(RegExp(r'[\\/]')).clamp(0, executablePath.length)),
  );

  String get _exeName => executablePath.split(RegExp(r'[\\/]')).last;

  /// Télécharge le paquet Windows de [release] ; renvoie le zip.
  Future<File> download(ReleaseInfo release, {DownloadProgress? onProgress}) async {
    final asset = release.windowsAsset;
    if (asset == null) throw StateError('La release ${release.tag} ne contient pas de paquet Windows');
    final dir = await Directory('${tempDir.path}${Platform.pathSeparator}dashtools-update-${release.version}')
        .create(recursive: true);
    final zip = File('${dir.path}${Platform.pathSeparator}${asset.name}');
    final client = _httpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(asset.downloadUrl);
      req.headers.set(HttpHeaders.userAgentHeader, 'DashTools-updater');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('Téléchargement refusé (${res.statusCode})');
      final total = res.contentLength > 0 ? res.contentLength : asset.size;
      final sink = zip.openWrite();
      var received = 0;
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 60))) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received != total) {
        throw HttpException('Téléchargement incomplet ($received / $total octets)');
      }
      return zip;
    } finally {
      client.close(force: true);
    }
  }

  /// Vrai si l'utilisateur courant peut écrire dans le dossier d'installation.
  Future<bool> canWriteInstallDir() async {
    final probe = File('${installDir.path}${Platform.pathSeparator}.dashtools-write-test');
    try {
      await probe.writeAsString('ok');
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Script PowerShell d'installation (exposé pour les tests).
  String buildScript({required File zip, required int appPid, required String logPath}) {
    String q(String s) => "'${s.replaceAll("'", "''")}'";
    final staging = '${zip.parent.path}\\extrait';
    return '''
\$ErrorActionPreference = 'Stop'
\$log = ${q(logPath)}
function Log(\$m) { Add-Content -Path \$log -Value ("[{0}] {1}" -f (Get-Date -Format s), \$m) }
\$zip = ${q(zip.path)}
\$staging = ${q(staging)}
\$target = ${q(installDir.path)}
\$exe = Join-Path \$target ${q(_exeName)}
try {
  Log "Attente de la fermeture de DashTools (PID $appPid)"
  Wait-Process -Id $appPid -Timeout 60 -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
  if (Test-Path \$staging) { Remove-Item \$staging -Recurse -Force }
  Log "Décompression de \$zip"
  Expand-Archive -Path \$zip -DestinationPath \$staging -Force
  # Le zip peut contenir un sous-dossier unique : on prend le dossier qui contient l'exécutable.
  \$src = (Get-ChildItem -Path \$staging -Filter ${q(_exeName)} -Recurse | Select-Object -First 1).DirectoryName
  if (-not \$src) { \$src = \$staging }
  for (\$i = 1; \$i -le 10; \$i++) {
    try {
      Copy-Item -Path (Join-Path \$src '*') -Destination \$target -Recurse -Force
      break
    } catch {
      if (\$i -eq 10) { throw }
      Log "Fichiers encore verrouillés, nouvel essai (\$i)"
      Start-Sleep -Seconds 1
    }
  }
  Log "Mise à jour installée dans \$target"
  Remove-Item \$staging -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item \$zip -Force -ErrorAction SilentlyContinue
} catch {
  Log "Échec : \$_"
}
Start-Process -FilePath \$exe -WorkingDirectory \$target
''';
  }

  /// Encode un script pour `-EncodedCommand` (UTF-16LE, base64) : évite les soucis de guillemets.
  static String encodeCommand(String script) {
    final bytes = <int>[];
    for (final u in script.codeUnits) {
      bytes
        ..add(u & 0xFF)
        ..add(u >> 8);
    }
    return base64.encode(bytes);
  }

  /// Écrit et lance le script d'installation. Renvoie `false` si l'UAC a été refusée.
  ///
  /// L'appelant doit ensuite fermer l'application (`exit(0)`).
  Future<bool> launchInstaller(File zip, {int? appPid}) async {
    final script = File('${zip.parent.path}${Platform.pathSeparator}installer.ps1');
    final logPath = '${tempDir.path}${Platform.pathSeparator}dashtools-update.log';
    // BOM UTF-8 : sans lui, Windows PowerShell 5 lit le script en ANSI (accents cassés).
    await script.writeAsBytes([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(buildScript(zip: zip, appPid: appPid ?? pid, logPath: logPath)),
    ]);
    final elevate = !await canWriteInstallDir();
    final args =
        "'-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File','\"${script.path.replaceAll("'", "''")}\"'";
    final command =
        "\$ErrorActionPreference = 'Stop'; "
        'Start-Process -FilePath powershell.exe -WindowStyle Hidden -ArgumentList $args${elevate ? ' -Verb RunAs' : ''}';
    final r = await _launch('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-EncodedCommand',
      encodeCommand(command),
    ]);
    return r.exitCode == 0;
  }
}
