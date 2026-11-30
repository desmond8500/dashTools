import 'package:flutter/foundation.dart';
import 'package:net_config/net_config.dart';

/// État du module Réseau : cartes du PC, droits, profils.
class NetworkController extends ChangeNotifier {
  NetworkController({NetBackend? backend, ProfileStore? store})
    : backend = backend ?? NetBackend.forCurrentPlatform(),
      store = store ?? ProfileStore();

  final NetBackend? backend;
  final ProfileStore store;

  List<NetAdapter> adapters = const [];
  List<NetProfile> profiles = const [];
  bool loading = false;
  bool? elevated;
  String? error;

  /// Carte en cours de modification (affiche une progression sur sa fiche).
  String? applyingId;

  bool _loaded = false;

  bool get supported => backend != null;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    await Future.wait([refresh(), loadProfiles()]);
  }

  Future<void> refresh() async {
    final b = backend;
    if (b == null) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([b.listAdapters(), b.isElevated()]);
      adapters = results[0] as List<NetAdapter>;
      elevated = results[1] as bool;
    } on NetConfigException catch (e) {
      error = e.toString();
    } on Object catch (e) {
      error = 'Lecture des cartes impossible : $e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  NetAdapter? adapterNamed(String? name) => adapters.where((a) => a.name == name).firstOrNull;

  /// Applique puis relit la configuration. Lève [NetConfigException].
  Future<String> apply(NetAdapter adapter, IpSettings settings) async {
    final b = backend;
    if (b == null) throw const NetConfigException('Non disponible sur cet appareil');
    applyingId = adapter.id;
    notifyListeners();
    try {
      final log = await b.apply(adapter, settings);
      // Laisser le temps au DHCP / à la pile IP de prendre la nouvelle adresse.
      await Future<void>.delayed(Duration(milliseconds: settings.dhcp ? 2500 : 800));
      await refresh();
      return log;
    } finally {
      applyingId = null;
      notifyListeners();
    }
  }

  Future<bool> relaunchElevated() async => await backend?.relaunchElevated() ?? false;

  // ----- Profils -----

  Future<void> loadProfiles() async {
    try {
      profiles = await store.load();
    } on Object catch (e) {
      error = 'Profils illisibles (${store.file.path}) : $e';
    }
    notifyListeners();
  }

  Future<void> _saveProfiles(List<NetProfile> next) async {
    profiles = List.unmodifiable(next);
    notifyListeners();
    await store.save(profiles);
  }

  String newProfileId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Future<void> saveProfile(NetProfile p) {
    final next = [...profiles];
    final i = next.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      next[i] = p;
    } else {
      next.add(p);
    }
    return _saveProfiles(next);
  }

  Future<void> deleteProfile(NetProfile p) => _saveProfiles([...profiles.where((e) => e.id != p.id)]);

  Future<void> moveProfile(int from, int to) {
    final next = [...profiles];
    final p = next.removeAt(from);
    next.insert(to > from ? to - 1 : to, p);
    return _saveProfiles(next);
  }

  /// Importe des profils (ajoute, ou remplace ceux de même nom). Retourne le nombre importé.
  Future<int> importProfiles(String json) async {
    final incoming = ProfileStore.parse(json);
    final next = [...profiles];
    for (final p in incoming) {
      final i = next.indexWhere((e) => e.name == p.name);
      final withId = NetProfile(
        id: i >= 0 ? next[i].id : newProfileId() + p.id,
        name: p.name,
        settings: p.settings,
        adapterName: p.adapterName,
      );
      if (i >= 0) {
        next[i] = withId;
      } else {
        next.add(withId);
      }
    }
    await _saveProfiles(next);
    return incoming.length;
  }

  String exportProfiles() => ProfileStore.export(profiles);
}
