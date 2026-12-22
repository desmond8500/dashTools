import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:project_store/project_store.dart';
import 'package:web_ie/web_ie.dart';

/// Projets, appareils et coffre des mots de passe.
class ProjectsController extends ChangeNotifier {
  ProjectsController({Future<ProjectFile> Function()? openFile, this.autoLock = const Duration(minutes: 10), this.web})
    : _openFile = openFile ?? _defaultFile;

  final Future<ProjectFile> Function() _openFile;

  /// Le coffre se reverrouille après ce délai sans utilisation.
  final Duration autoLock;

  /// Navigateur IE pour l'interface web des appareils ; bouton masqué si `null`.
  final WebOpener? web;

  ProjectFile? _file;
  Future<void>? _loading;
  ProjectData _data = const ProjectData();
  Vault? _vault;
  Timer? _lockTimer;

  /// Fichier illisible : l'enregistrement est bloqué pour ne rien écraser.
  String? error;
  bool loaded = false;

  String? selectedId;
  final Set<String> collapsed = {};

  static Future<ProjectFile> _defaultFile() async {
    if (Platform.isAndroid) {
      // Dossier privé de l'app, fourni par MainActivity (path_provider ajouterait
      // une DLL Java inutile au build Windows).
      final dir = await const MethodChannel('dashtools/storage').invokeMethod<String>('filesDir');
      return ProjectFile(File('$dir/projects.json'));
    }
    return ProjectFile(ProjectFile.defaultFile());
  }

  // --- Lecture ---

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final file = _file = await _openFile();
      _data = await file.load();
      error = null;
      loaded = true;
    } on Object catch (e) {
      final why = e is FormatException ? e.message : '$e';
      error = 'Impossible de lire ${_file?.file.path ?? 'les projets'} : $why';
      _loading = null; // permet de réessayer
    }
    notifyListeners();
  }

  List<Project> get projects => _data.projects;
  List<SavedDevice> get devices => _data.devices;
  CloudAccount? get imouCloud => _data.imouCloud;

  Project? project(String? id) => projects.where((p) => p.id == id).firstOrNull;
  SavedDevice? device(String? id) => devices.where((d) => d.id == id).firstOrNull;
  Project? get selected => project(selectedId);

  List<Project> children(String? parentId) => _sorted(
    projects.where((p) => parentId == null ? project(p.parentId) == null : p.parentId == parentId),
    (p) => p.name,
  );

  /// Projet et tous ses sous-projets.
  Set<String> subtree(String id) {
    final ids = {id};
    var size = 0;
    while (ids.length != size) {
      size = ids.length;
      ids.addAll([
        for (final p in projects)
          if (ids.contains(p.parentId)) p.id,
      ]);
    }
    return ids;
  }

  List<SavedDevice> devicesIn(String projectId) =>
      _sorted(devices.where((d) => d.projectId == projectId), (d) => d.name);

  int countIn(String projectId) {
    final ids = subtree(projectId);
    return devices.where((d) => ids.contains(d.projectId)).length;
  }

  List<SavedDevice> search(String query) => _sorted(devices.where((d) => d.matches(query.trim())), (d) => d.name);

  /// « Hôtel › Bâtiment A › Étage 1 ».
  String path(String projectId) {
    final names = <String>[];
    final seen = <String>{};
    for (var p = project(projectId); p != null && seen.add(p.id); p = project(p.parentId)) {
      names.insert(0, p.name);
    }
    return names.join(' › ');
  }

  /// Arborescence à plat, avec la profondeur de chaque projet.
  List<(Project, int)> tree({Set<String> hiddenChildrenOf = const {}}) {
    final out = <(Project, int)>[];
    void visit(String? parent, int depth) {
      for (final p in children(parent)) {
        out.add((p, depth));
        if (!hiddenChildrenOf.contains(p.id)) visit(p.id, depth + 1);
      }
    }

    visit(null, 0);
    return out;
  }

  static List<T> _sorted<T>(Iterable<T> items, String Function(T) key) =>
      items.toList()..sort((a, b) => key(a).toLowerCase().compareTo(key(b).toLowerCase()));

  void select(String? id) {
    selectedId = id;
    notifyListeners();
  }

  void toggle(String id) {
    if (!collapsed.remove(id)) collapsed.add(id);
    notifyListeners();
  }

  // --- Écriture ---

  /// Applique [next] et l'écrit ; revient en arrière si l'écriture échoue.
  Future<void> _commit({
    List<Project>? projects,
    List<SavedDevice>? devices,
    VaultHeader? Function()? vault,
    CloudAccount? Function()? imouCloud,
  }) async {
    await load();
    final file = _file;
    if (!loaded || file == null) throw StateError(error ?? 'Projets non chargés');
    final before = _data;
    final next = _data = ProjectData(
      projects: projects ?? before.projects,
      devices: devices ?? before.devices,
      vault: vault == null ? before.vault : vault(),
      imouCloud: imouCloud == null ? before.imouCloud : imouCloud(),
    );
    notifyListeners();
    try {
      await file.save(next);
    } on Object {
      if (identical(_data, next)) _data = before;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> saveProject(Project p) => _commit(projects: _replace(projects, p, (e) => e.id));

  /// Supprime le projet, ses sous-projets et leurs appareils.
  Future<void> deleteProject(String id) async {
    final ids = subtree(id);
    final parent = project(id)?.parentId;
    await _commit(
      projects: [
        for (final p in projects)
          if (!ids.contains(p.id)) p,
      ],
      devices: [
        for (final d in devices)
          if (!ids.contains(d.projectId)) d,
      ],
    );
    if (ids.contains(selectedId)) select(parent);
  }

  Future<void> saveDevices(List<SavedDevice> changed) {
    var list = devices;
    for (final d in changed) {
      list = _replace(list, d, (e) => e.id);
    }
    return _commit(devices: list);
  }

  Future<void> deleteDevice(String id) => _commit(
    devices: [
      for (final d in devices)
        if (d.id != id) d,
    ],
  );

  Future<void> saveImouCloud(CloudAccount? account) => _commit(imouCloud: () => account);

  static List<T> _replace<T>(List<T> list, T item, String Function(T) id) {
    final i = list.indexWhere((e) => id(e) == id(item));
    return i < 0 ? [...list, item] : ([...list]..[i] = item);
  }

  // --- Coffre ---

  bool get hasVault => _data.vault != null;
  bool get unlocked => _vault != null;

  Future<void> createVault(String master) async {
    if (hasVault) throw StateError('Un mot de passe maître existe déjà');
    final v = await Vault.create(master);
    await _commit(vault: () => v.header);
    _opened(v);
  }

  /// Lève [WrongMasterPassword] si [master] n'est pas le bon.
  Future<void> unlock(String master) async => _opened(await Vault.unlock(_data.vault!, master));

  Future<void> changeMaster(String current, String next) async {
    final v = await (await Vault.unlock(_data.vault!, current)).changeMaster(next);
    await _commit(vault: () => v.header);
    _opened(v);
  }

  /// Mot de passe maître oublié : efface les mots de passe, garde tout le reste.
  Future<void> resetVault() async {
    await _commit(devices: [for (final d in devices) d.withPassword(null)], vault: () => null, imouCloud: () => null);
    lock();
  }

  void lock() {
    _lockTimer?.cancel();
    _vault = null;
    notifyListeners();
  }

  void _opened(Vault v) {
    _vault = v;
    _touch();
    notifyListeners();
  }

  Vault _touch() {
    _lockTimer?.cancel();
    _lockTimer = Timer(autoLock, lock);
    return _vault ?? (throw StateError('Coffre verrouillé'));
  }

  Future<Secret> encrypt(String password, String deviceId) => _touch().encrypt(password, deviceId);
  Future<String> decrypt(SavedDevice d) => decryptSecret(d.password!, d.id);
  Future<String> decryptSecret(Secret secret, String context) => _touch().decrypt(secret, context);

  @override
  void dispose() {
    _lockTimer?.cancel();
    super.dispose();
  }
}
