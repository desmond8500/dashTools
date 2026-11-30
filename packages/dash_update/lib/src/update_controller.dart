import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_version.dart';
import 'release.dart';
import 'update_checker.dart';
import 'windows_installer.dart';

enum UpdateStatus { idle, checking, upToDate, available, downloading, installing, error }

/// État partagé des mises à jour (bannière au démarrage + page « Mises à jour »).
class UpdateController extends ChangeNotifier {
  UpdateController({
    UpdateChecker? checker,
    this.installer,
    Future<String> Function()? currentVersion,
    void Function()? exitApp,
    bool? canInstall,
  }) : checker = checker ?? UpdateChecker(),
       _currentVersion = currentVersion ?? _packageVersion,
       _exitApp = exitApp ?? (() => exit(0)),
       canInstall = canInstall ?? WindowsUpdateInstaller.isSupported;

  final UpdateChecker checker;

  /// Installateur Windows (créé à la demande si absent).
  final WindowsUpdateInstaller? installer;
  final Future<String> Function() _currentVersion;
  final void Function() _exitApp;

  /// Installation intégrée possible (Windows) ; sinon on renvoie vers la page de la release.
  final bool canInstall;

  UpdateStatus status = UpdateStatus.idle;
  AppVersion? current;
  ReleaseInfo? latest;
  String? error;
  DateTime? lastCheck;

  /// Avancement du téléchargement, de 0 à 1 (`null` si la taille est inconnue).
  double? progress;

  /// Bannière masquée par l'utilisateur pour cette version.
  bool dismissed = false;

  bool get updateAvailable => latest != null && current != null && latest!.version > current!;

  bool get busy =>
      status == UpdateStatus.checking || status == UpdateStatus.downloading || status == UpdateStatus.installing;

  static Future<String> _packageVersion() async => (await PackageInfo.fromPlatform()).version;

  Future<AppVersion> loadCurrent() async {
    if (current != null) return current!;
    final v = AppVersion.tryParse(await _currentVersion()) ?? const AppVersion(0, 0, 0);
    current = v;
    notifyListeners();
    return v;
  }

  Future<void> check() async {
    if (busy) return;
    _set(UpdateStatus.checking);
    try {
      final result = await checker.check(await loadCurrent());
      latest = result.latest;
      lastCheck = DateTime.now();
      error = null;
      _set(result.updateAvailable ? UpdateStatus.available : UpdateStatus.upToDate);
    } catch (e) {
      error = 'Impossible de vérifier les mises à jour : ${_message(e)}';
      _set(UpdateStatus.error);
    }
  }

  /// Télécharge et installe la dernière version (Windows), puis ferme l'application.
  Future<void> install() async {
    final release = latest;
    if (release == null || !canInstall || busy) return;
    final installer = this.installer ?? WindowsUpdateInstaller();
    progress = 0;
    _set(UpdateStatus.downloading);
    try {
      final zip = await installer.download(
        release,
        onProgress: (received, total) {
          progress = total > 0 ? received / total : null;
          notifyListeners();
        },
      );
      _set(UpdateStatus.installing);
      if (!await installer.launchInstaller(zip)) {
        error = 'Installation annulée : la confirmation administrateur (UAC) a été refusée.';
        _set(UpdateStatus.error);
        return;
      }
      _exitApp();
    } catch (e) {
      error = 'Échec de la mise à jour : ${_message(e)}';
      _set(UpdateStatus.error);
    }
  }

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  void _set(UpdateStatus s) {
    status = s;
    notifyListeners();
  }

  static String _message(Object e) => switch (e) {
    SocketException() => 'pas de connexion à GitHub',
    HttpException(:final message) => message,
    StateError(:final message) => message,
    _ => '$e',
  };
}
