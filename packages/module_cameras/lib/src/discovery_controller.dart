import 'dart:async';

import 'package:cam_net/cam_net.dart';
import 'package:flutter/foundation.dart';

/// État de la page de découverte.
class DiscoveryController extends ChangeNotifier {
  DiscoveryController({DiscoveryService Function()? serviceFactory})
    : _serviceFactory = serviceFactory ?? DiscoveryService.new;

  final DiscoveryService Function() _serviceFactory;

  String rangesText = '';
  bool useSadp = true;
  bool useOnvif = true;
  bool useScan = true;
  bool showOther = false;
  Set<Vendor> vendors = {Vendor.hikvision, Vendor.honeywell};

  List<DiscoveredCamera> cameras = const [];
  ScanProgress? progress;
  bool running = false;
  String? error;
  List<String> warnings = const [];

  DiscoveryService? _service;
  StreamSubscription<DiscoverySnapshot>? _sub;

  /// Préremplit la plage avec les /24 des interfaces locales.
  Future<void> loadLocalRanges() async {
    if (rangesText.isNotEmpty) return;
    try {
      final subnets = await IpRange.localSubnets();
      rangesText = subnets.map((r) => '${intToIp(r.start - 1)}/24').toSet().join(', ');
      notifyListeners();
    } on Object {
      // Pas d'interface lisible (bac à sable mobile) : l'utilisateur saisit la plage.
    }
  }

  void update(void Function(DiscoveryController c) change) {
    change(this);
    notifyListeners();
  }

  void start() {
    stop();
    error = null;
    List<IpRange> ranges = const [];
    if (useScan) {
      try {
        ranges = IpRange.parseList(rangesText);
      } on FormatException catch (e) {
        error = e.message;
        notifyListeners();
        return;
      }
    }
    if (!useSadp && !useOnvif && ranges.isEmpty) {
      error = 'Activez au moins une méthode de recherche';
      notifyListeners();
      return;
    }
    running = true;
    cameras = const [];
    progress = null;
    warnings = const [];
    notifyListeners();
    final service = _service = _serviceFactory();
    _sub = service
        .run(
          DiscoveryOptions(
            useSadp: useSadp,
            useOnvifMulticast: useOnvif,
            ranges: ranges,
            vendors: vendors,
            showOtherOnvif: showOther,
          ),
        )
        .listen(
          (snap) {
            cameras = snap.cameras;
            progress = snap.scanProgress;
            warnings = snap.errors;
            running = snap.running;
            notifyListeners();
          },
          onDone: () {
            running = false;
            notifyListeners();
          },
        );
  }

  void stop() {
    _sub?.cancel();
    _service?.cancel();
    _sub = null;
    _service = null;
    if (running) {
      running = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
