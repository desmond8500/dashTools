import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// Profils enregistrés dans un fichier JSON du dossier de configuration utilisateur.
///
/// Windows : `%APPDATA%\DashTools\network_profiles.json`
/// macOS : `~/Library/Application Support/DashTools/network_profiles.json`
/// Linux : `$XDG_CONFIG_HOME/DashTools/network_profiles.json` (`~/.config` par défaut)
class ProfileStore {
  ProfileStore([File? file]) : file = file ?? defaultFile();

  final File file;

  static File defaultFile() {
    final env = Platform.environment;
    final sep = Platform.pathSeparator;
    final String base;
    if (Platform.isWindows) {
      base = env['APPDATA'] ?? '${env['USERPROFILE']}${sep}AppData${sep}Roaming';
    } else if (Platform.isMacOS) {
      base = '${env['HOME']}/Library/Application Support';
    } else {
      base = env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
    }
    return File('$base${sep}DashTools${sep}network_profiles.json');
  }

  Future<List<NetProfile>> load() async {
    if (!await file.exists()) return const [];
    final text = (await file.readAsString()).trim();
    if (text.isEmpty) return const [];
    final j = jsonDecode(text);
    final list = j is Map ? j['profiles'] : j;
    return [
      for (final p in (list as List? ?? const []).whereType<Map>()) NetProfile.fromJson(p.cast<String, Object?>()),
    ];
  }

  Future<void> save(List<NetProfile> profiles) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'profiles': [for (final p in profiles) p.toJson()],
      }),
    );
    await tmp.rename(file.path);
  }

  /// Export / import (partage de profils entre PC).
  static String export(List<NetProfile> profiles) => const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'profiles': [for (final p in profiles) p.toJson()],
  });

  static List<NetProfile> parse(String text) {
    final j = jsonDecode(text);
    final list = j is Map ? j['profiles'] : j;
    return [for (final p in (list as List).whereType<Map>()) NetProfile.fromJson(p.cast<String, Object?>())];
  }
}
