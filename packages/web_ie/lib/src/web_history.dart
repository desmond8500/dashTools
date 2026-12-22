import 'dart:convert';
import 'dart:io';

import 'ie_browser.dart';

/// Adresse déjà ouverte, avec la version d'IE qui lui convient.
class WebVisit {
  const WebVisit(this.url, {this.mode = IeMode.ie7, this.name = ''});

  final Uri url;
  final IeMode mode;

  /// Nom de l'appareil, quand elle vient d'un projet ou de la page Caméras.
  final String name;

  Map<String, Object?> toJson() => {'url': '$url', 'mode': mode.version, if (name.isNotEmpty) 'name': name};

  static WebVisit? fromJson(Map<Object?, Object?> j) {
    final url = IeBrowser.parseAddress('${j['url'] ?? ''}');
    return url == null ? null : WebVisit(url, mode: IeMode.parse(j['mode']), name: '${j['name'] ?? ''}');
  }
}

/// Dernières adresses ouvertes (`web_addresses.json`, à côté de `projects.json`).
///
/// Sans fichier, elles restent en mémoire (tests). Une lecture ou une écriture
/// impossible est ignorée : ce n'est qu'un historique.
class WebHistory {
  WebHistory([this.file]);

  factory WebHistory.standard() {
    final sep = Platform.pathSeparator;
    final base = Platform.environment['APPDATA'];
    return WebHistory(base == null ? null : File('$base${sep}DashTools${sep}web_addresses.json'));
  }

  static const maxEntries = 20;

  final File? file;
  late final List<WebVisit> _entries = _load();

  /// La plus récente en premier.
  List<WebVisit> get entries => List.unmodifiable(_entries);

  /// Version d'IE utilisée la dernière fois pour [url].
  IeMode? modeOf(Uri url) => _entries.where((v) => v.url == url).firstOrNull?.mode;

  void add(WebVisit visit) {
    final name = visit.name.isNotEmpty ? visit.name : _entries.where((v) => v.url == visit.url).firstOrNull?.name ?? '';
    _entries
      ..removeWhere((v) => v.url == visit.url)
      ..insert(0, WebVisit(visit.url, mode: visit.mode, name: name));
    if (_entries.length > maxEntries) _entries.removeRange(maxEntries, _entries.length);
    _save();
  }

  void remove(WebVisit visit) {
    _entries.removeWhere((v) => v.url == visit.url);
    _save();
  }

  List<WebVisit> _load() {
    try {
      final f = file;
      if (f == null || !f.existsSync()) return [];
      return [
        for (final j in (jsonDecode(f.readAsStringSync()) as List).whereType<Map<Object?, Object?>>())
          ?WebVisit.fromJson(j),
      ];
    } on Object {
      return [];
    }
  }

  void _save() {
    try {
      file?.parent.createSync(recursive: true);
      file?.writeAsStringSync(jsonEncode([for (final v in _entries) v.toJson()]));
    } on FileSystemException {
      // Dossier non modifiable : l'historique vaut pour cette session.
    }
  }
}

/// Ouvre une adresse et la retient ; partagé par tous les modules.
class WebOpener {
  WebOpener({IeBrowser? browser, WebHistory? history})
    : browser = browser ?? IeBrowser(),
      history = history ?? WebHistory.standard();

  final IeBrowser browser;
  final WebHistory history;

  /// Sans [mode], reprend la version utilisée la dernière fois, sinon IE7.
  Future<void> open(Uri url, {IeMode? mode, String name = ''}) async {
    final m = mode ?? history.modeOf(url) ?? IeMode.ie7;
    await browser.open(url, mode: m);
    history.add(WebVisit(url, mode: m, name: name));
  }
}
