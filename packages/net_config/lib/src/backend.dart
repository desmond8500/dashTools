import 'dart:convert';
import 'dart:io';

import 'linux_backend.dart';
import 'macos_backend.dart';
import 'models.dart';
import 'windows_backend.dart';

/// Résultat d'une commande système.
class CommandResult {
  const CommandResult(this.exitCode, this.stdout, [this.stderr = '']);
  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;
  String get output => [stdout.trim(), stderr.trim()].where((s) => s.isNotEmpty).join('\n');
}

/// Exécution de commandes, remplaçable dans les tests.
abstract class CommandRunner {
  const CommandRunner();
  Future<CommandResult> run(String executable, List<String> args);
}

class SystemCommandRunner extends CommandRunner {
  const SystemCommandRunner();

  @override
  Future<CommandResult> run(String executable, List<String> args) async {
    try {
      final r = await Process.run(
        executable,
        args,
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
      );
      return CommandResult(r.exitCode, r.stdout as String, r.stderr as String);
    } on ProcessException catch (e) {
      return CommandResult(127, '', '$executable : ${e.message}');
    }
  }
}

/// Lecture / écriture de la configuration réseau pour un système donné.
abstract class NetBackend {
  const NetBackend();

  /// Nom de l'outil système utilisé (affiché à l'utilisateur).
  String get toolName;

  /// Le processus a déjà les droits d'administration.
  Future<bool> isElevated();

  /// Sans droits admin, chaque application ouvre une demande d'élévation.
  String get elevationHint;

  /// Relance l'application avec les droits admin (Windows). Null si non géré.
  Future<bool>? relaunchElevated() => null;

  Future<List<NetAdapter>> listAdapters();

  /// Applique [settings] sur [adapter]. Lève [NetConfigException] en cas d'échec.
  /// Retourne le journal des commandes exécutées.
  Future<String> apply(NetAdapter adapter, IpSettings settings);

  /// Backend du système courant, ou null si non pris en charge (Android, iOS).
  static NetBackend? forCurrentPlatform({CommandRunner runner = const SystemCommandRunner()}) {
    if (Platform.isWindows) return WindowsNetBackend(runner: runner);
    if (Platform.isLinux) return LinuxNetBackend(runner: runner);
    if (Platform.isMacOS) return MacNetBackend(runner: runner);
    return null;
  }
}
