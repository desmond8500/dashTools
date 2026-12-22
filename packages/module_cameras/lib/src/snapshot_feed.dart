import 'dart:async';

import 'package:cam_net/cam_net.dart';
import 'package:flutter/foundation.dart';

/// Aperçu d'une caméra rafraîchi toutes les 2 s, plus vite pendant un mouvement PTZ.
class SnapshotFeed extends ChangeNotifier {
  SnapshotFeed(this.conf) {
    _load();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (_boost > 0) _boost--;
      if (_boost > 0 || t.tick % 4 == 0) _load();
    });
  }

  final CameraConfigurator conf;

  /// Dernière image ; `null` si la caméra n'en fournit pas.
  Uint8List? image;

  Timer? _timer;
  int _boost = 0;
  int _failures = 0;
  bool _loading = false;
  bool _disposed = false;

  /// Rafraîchit plus souvent pendant quelques secondes.
  void boost() => _boost = 10;

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    final bytes = await conf.snapshot();
    _loading = false;
    if (_disposed) return;
    if (bytes != null) {
      _failures = 0;
      image = Uint8List.fromList(bytes);
      return notifyListeners();
    }
    // Une image ratée arrive ; sans aucune image ou après trois échecs, on n'insiste plus.
    if (image != null && ++_failures < 3) return;
    _timer?.cancel();
    image = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
