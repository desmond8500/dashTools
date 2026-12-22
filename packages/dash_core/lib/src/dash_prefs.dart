import 'dart:convert';
import 'dart:io';

/// Préférences d'affichage (panneaux repliés...), gardées d'un lancement à l'autre.
///
/// Sans fichier, elles restent en mémoire (tests). Une lecture ou une écriture
/// impossible est ignorée : ce ne sont que des préférences.
class DashPrefs {
  DashPrefs([this.file]) {
    try {
      final f = file;
      if (f == null || !f.existsSync()) return;
      _values.addAll((jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>());
    } on Object {
      // Fichier illisible : valeurs par défaut.
    }
  }

  /// `ui.json`, dans le même dossier que les projets et les profils réseau.
  factory DashPrefs.standard() {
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
    return DashPrefs(File('$base${sep}DashTools${sep}ui.json'));
  }

  final File? file;
  final _values = <String, Object?>{};

  bool flag(String key) => _values[key] == true;

  void setFlag(String key, bool value) {
    _values[key] = value;
    try {
      file?.parent.createSync(recursive: true);
      file?.writeAsStringSync(jsonEncode(_values));
    } on Object {
      // Dossier non modifiable : la préférence vaut pour cette session.
    }
  }
}
