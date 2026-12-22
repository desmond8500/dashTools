import 'dart:io';
import 'dart:typed_data';

/// Version d'Internet Explorer imitée.
enum IeMode {
  ie7(7),
  ie8(8),
  ie9(9),
  ie10(10),
  ie11(11);

  const IeMode(this.version);
  final int version;
  String get label => 'Internet Explorer $version';

  static IeMode parse(Object? version) => values.firstWhere((m) => m.version == version, orElse: () => ie7);
}

class IeBrowserException implements Exception {
  const IeBrowserException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Ouvre `DashToolsWeb.exe`, livré à côté de `dashtools.exe`.
///
/// Le programme est d'abord copié dans `%LOCALAPPDATA%\DashTools\web` : dans
/// l'exe portable il n'existe que dans un système de fichiers virtuel, et dans
/// le dossier d'installation une fenêtre ouverte bloquerait la mise à jour.
class IeBrowser {
  IeBrowser({File? source, Directory? cacheDir, Future<void> Function(String exe, List<String> args)? launcher})
    : source = source ?? File('${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$exeName'),
      cacheDir = cacheDir ?? Directory('${_localAppData()}${Platform.pathSeparator}web'),
      _launch = launcher ?? _start;

  static const exeName = 'DashToolsWeb.exe';

  /// Le moteur d'Internet Explorer n'existe que sous Windows.
  static bool get isSupported => Platform.isWindows;

  final File source;
  final Directory cacheDir;
  final Future<void> Function(String exe, List<String> args) _launch;

  static String _localAppData() {
    final base = Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
    return '$base${Platform.pathSeparator}DashTools';
  }

  static Future<void> _start(String exe, List<String> args) =>
      Process.start(exe, args, mode: ProcessStartMode.detached, workingDirectory: File(exe).parent.path);

  /// Adresse saisie : `http://` est ajouté si besoin. `null` si elle est invalide.
  /// Les identifiants placés dans l'adresse sont retirés (le moteur les refuse).
  static Uri? parseAddress(String text) {
    final t = text.trim();
    if (t.isEmpty || t.contains(RegExp(r'[\s"]'))) return null;
    final u = Uri.tryParse(t.contains('://') ? t : 'http://$t');
    if (u == null || (u.scheme != 'http' && u.scheme != 'https') || u.host.isEmpty) return null;
    final clean = u.userInfo.isEmpty ? u : u.replace(userInfo: '');
    return clean.path.isEmpty ? clean.replace(path: '/') : clean;
  }

  /// Interface web d'un appareil d'après ses ports connus.
  static Uri? deviceAddress(String ip, {int? httpPort, int? httpsPort}) {
    if (ip.trim().isEmpty) return null;
    final https = httpPort == null && httpsPort != null;
    final port = https ? httpsPort : httpPort ?? 80;
    final host = ip.contains(':') ? '[${ip.trim()}]' : ip.trim();
    return parseAddress('${https ? 'https' : 'http'}://$host${port == (https ? 443 : 80) ? '' : ':$port'}');
  }

  Future<void> open(Uri url, {IeMode mode = IeMode.ie7}) async {
    try {
      final exe = await _install();
      await _launch(exe.path, ['--mode', '${mode.version}', '$url']);
    } on FileSystemException catch (e) {
      throw IeBrowserException('Navigateur IE introuvable ou illisible : ${e.path ?? source.path}');
    } on ProcessException catch (e) {
      throw IeBrowserException('Le navigateur IE n\'a pas démarré : ${e.message}');
    }
  }

  /// Copie de cette version du programme, dans un dossier à son empreinte.
  Future<File> _install() async {
    final bytes = await source.readAsBytes();
    final dir = Directory('${cacheDir.path}${Platform.pathSeparator}${_fingerprint(bytes)}');
    final exe = File('${dir.path}${Platform.pathSeparator}$exeName');
    if (await exe.exists() && await exe.length() == bytes.length) return exe;
    await _removeOldCopies();
    await dir.create(recursive: true);
    final tmp = File('${exe.path}.$pid.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    return tmp.rename(exe.path);
  }

  Future<void> _removeOldCopies() async {
    if (!await cacheDir.exists()) return;
    await for (final d in cacheDir.list()) {
      try {
        await d.delete(recursive: true);
      } on FileSystemException {
        // Une fenêtre de l'ancienne version est encore ouverte.
      }
    }
  }

  /// FNV-1a 32 bits : distingue les versions, sans rôle de sécurité.
  static String _fingerprint(Uint8List bytes) {
    var h = 0x811C9DC5;
    for (final b in bytes) {
      h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}
