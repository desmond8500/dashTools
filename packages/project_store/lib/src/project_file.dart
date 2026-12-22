import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'vault.dart';

/// Contenu du fichier `projects.json`.
class ProjectData {
  const ProjectData({this.projects = const [], this.devices = const [], this.vault, this.imouCloud});

  final List<Project> projects;
  final List<SavedDevice> devices;

  /// `null` tant qu'aucun mot de passe maître n'a été choisi.
  final VaultHeader? vault;

  final CloudAccount? imouCloud;

  static const version = 1;

  Map<String, Object?> toJson() => {
    'version': version,
    'vault': ?vault?.toJson(),
    'imouCloud': ?imouCloud?.toJson(),
    'projects': [for (final p in projects) p.toJson()],
    'devices': [for (final d in devices) d.toJson()],
  };

  factory ProjectData.fromJson(Map<String, Object?> j) {
    if ((j['version'] as int? ?? 1) > version) {
      throw const FormatException('Fichier créé par une version plus récente de DashTools');
    }
    List<Map<String, Object?>> list(String k) => [
      for (final e in (j[k] as List?) ?? const []) (e as Map).cast<String, Object?>(),
    ];
    return ProjectData(
      vault: VaultHeader.fromJson(j['vault']),
      imouCloud: CloudAccount.fromJson(j['imouCloud']),
      projects: [for (final p in list('projects')) Project.fromJson(p)],
      devices: [for (final d in list('devices')) SavedDevice.fromJson(d)],
    );
  }
}

/// Lecture et écriture de `projects.json`, dans le même dossier que les profils réseau.
///
/// Windows : `%APPDATA%\DashTools`, macOS : `~/Library/Application Support/DashTools`,
/// Linux : `$XDG_CONFIG_HOME/DashTools`. iOS : même chemin que macOS, dans
/// le dossier de l'app. Android : passer le dossier privé de l'app.
class ProjectFile {
  ProjectFile(this.file);

  final File file;
  Future<void> _pending = Future.value();

  static File defaultFile() {
    final env = Platform.environment;
    final sep = Platform.pathSeparator;
    final String base;
    if (Platform.isWindows) {
      base = env['APPDATA'] ?? '${env['USERPROFILE']}${sep}AppData${sep}Roaming';
    } else if (Platform.isMacOS || Platform.isIOS) {
      base = '${env['HOME']}/Library/Application Support';
    } else {
      base = env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
    }
    return File('$base${sep}DashTools${sep}projects.json');
  }

  /// Lève une exception si le fichier existe mais n'est pas lisible : l'appelant
  /// ne doit alors rien écrire, sous peine d'effacer les données.
  Future<ProjectData> load() async {
    if (!await file.exists()) return const ProjectData();
    return ProjectData.fromJson((jsonDecode(await file.readAsString()) as Map).cast<String, Object?>());
  }

  /// Écritures faites l'une après l'autre, via un fichier temporaire.
  Future<void> save(ProjectData data) {
    final text = const JsonEncoder.withIndent('  ').convert(data.toJson());
    final write = _pending.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(file.path);
    });
    _pending = write.catchError((Object _) {});
    return write;
  }
}
