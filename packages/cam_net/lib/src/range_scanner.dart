import 'dart:async';
import 'dart:io';

import 'fingerprint.dart';
import 'ip_range.dart';
import 'models.dart';

/// Événement émis pendant un scan.
sealed class ScanEvent {}

class ScanProgress extends ScanEvent {
  ScanProgress(this.done, this.total);
  final int done;
  final int total;
  double get ratio => total == 0 ? 1 : done / total;
}

class ScanFound extends ScanEvent {
  ScanFound(this.camera);
  final DiscoveredCamera camera;
}

/// Scan TCP d'une ou plusieurs plages IP, suivi d'une identification des hôtes.
///
/// Fonctionne au travers des routeurs et VPN, contrairement au multicast :
/// c'est la méthode pour « n'importe quelle plage réseau ».
class RangeScanner {
  RangeScanner({
    this.ports = defaultPorts,
    this.concurrency = 64,
    this.connectTimeout = const Duration(milliseconds: 700),
    Fingerprinter? fingerprinter,
    this.includeUnknown = false,
  }) : fingerprinter = fingerprinter ?? Fingerprinter();

  /// HTTP, HTTPS, SDK Hikvision, RTSP, SDK Dahua et ports web alternatifs.
  static const defaultPorts = [80, 443, 8000, 554, 37777, 8080, 8443];

  final List<int> ports;
  final int concurrency;
  final Duration connectTimeout;
  final Fingerprinter fingerprinter;
  final bool includeUnknown;

  bool _cancelled = false;

  void cancel() => _cancelled = true;

  Stream<ScanEvent> scan(List<IpRange> ranges) {
    _cancelled = false;
    final controller = StreamController<ScanEvent>();
    final total = ranges.fold<int>(0, (n, r) => n + r.length);
    final it = ranges.expand((r) => r.addresses).iterator;
    var done = 0;

    Future<void> worker() async {
      while (!_cancelled) {
        final String ip;
        if (!it.moveNext()) return;
        ip = it.current;
        final open = await openPorts(ip);
        if (open.isNotEmpty && !_cancelled) {
          final cam = await fingerprinter.identify(ip, open, includeUnknown: includeUnknown);
          if (cam != null && !controller.isClosed) controller.add(ScanFound(cam));
        }
        done++;
        if (!controller.isClosed && (done % 8 == 0 || done == total)) {
          controller.add(ScanProgress(done, total));
        }
      }
    }

    controller.onListen = () async {
      controller.add(ScanProgress(0, total));
      await Future.wait(List.generate(concurrency.clamp(1, 512), (_) => worker()));
      if (!controller.isClosed) {
        controller.add(ScanProgress(done, total));
        await controller.close();
      }
    };
    controller.onCancel = cancel;
    return controller.stream;
  }

  Future<Set<int>> openPorts(String ip) async {
    final results = await Future.wait(ports.map((p) async {
      try {
        final s = await Socket.connect(ip, p, timeout: connectTimeout);
        s.destroy();
        return p;
      } on Object {
        return null;
      }
    }));
    return results.whereType<int>().toSet();
  }
}
