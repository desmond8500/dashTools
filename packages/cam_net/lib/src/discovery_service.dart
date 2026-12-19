import 'dart:async';

import 'hikvision_isapi.dart';
import 'http_auth.dart';
import 'ip_range.dart';
import 'models.dart';
import 'onvif.dart';
import 'range_scanner.dart';
import 'sadp.dart';
import 'ws_discovery.dart';

/// Options d'une recherche.
class DiscoveryOptions {
  const DiscoveryOptions({
    this.useSadp = true,
    this.useOnvifMulticast = true,
    this.ranges = const [],
    this.vendors = const {Vendor.hikvision, Vendor.honeywell},
    this.showOtherOnvif = true,
    this.multicastTimeout = const Duration(seconds: 3),
  });

  final bool useSadp;
  final bool useOnvifMulticast;

  /// Plages à scanner en unicast ; vide = pas de scan.
  final List<IpRange> ranges;

  /// Marques à remonter (les « inconnus » ONVIF selon [showOtherOnvif]).
  final Set<Vendor> vendors;
  final bool showOtherOnvif;
  final Duration multicastTimeout;
}

/// État courant d'une recherche, émis à chaque changement.
class DiscoverySnapshot {
  DiscoverySnapshot(this.cameras, {this.scanProgress, this.running = true, this.errors = const []});
  final List<DiscoveredCamera> cameras;
  final ScanProgress? scanProgress;
  final bool running;
  final List<String> errors;
}

/// Lance en parallèle SADP, WS-Discovery et le scan de plages, et fusionne
/// les résultats (par MAC, sinon par IP).
class DiscoveryService {
  /// Les sources peuvent être injectées (tests) ; sinon créées avec les options.
  DiscoveryService({this.sadp, this.ws, this.scanner});

  final SadpDiscovery? sadp;
  final WsDiscovery? ws;
  final RangeScanner? scanner;
  RangeScanner? _activeScanner;
  final _subs = <StreamSubscription<Object?>>[];

  void cancel() {
    _activeScanner?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  Stream<DiscoverySnapshot> run(DiscoveryOptions opt) {
    final byKey = <String, DiscoveredCamera>{};
    final errors = <String>[];
    ScanProgress? progress;
    var pending = 0;
    late StreamController<DiscoverySnapshot> out;

    bool wanted(DiscoveredCamera c) =>
        opt.vendors.contains(c.vendor) ||
        (opt.showOtherOnvif && (c.vendor == Vendor.onvifGeneric || c.vendor == Vendor.unknown));

    void emit() {
      if (out.isClosed) return;
      final list = byKey.values.where(wanted).toList()
        ..sort((a, b) => ipToIntSafe(a.ip).compareTo(ipToIntSafe(b.ip)));
      out.add(DiscoverySnapshot(list, scanProgress: progress, running: pending > 0, errors: List.of(errors)));
    }

    void add(DiscoveredCamera cam) {
      // Fusion : même MAC, ou même IP.
      DiscoveredCamera? existing = byKey[cam.key];
      existing ??= byKey.values.where((c) => c.ip == cam.ip).firstOrNull;
      if (existing != null) {
        existing.mergeFrom(cam);
        if (existing.key != cam.key) {
          byKey.removeWhere((_, v) => identical(v, existing));
          byKey[existing.key] = existing;
        }
      } else {
        byKey[cam.key] = cam;
      }
      emit();
    }

    void track<T>(Stream<T> s, void Function(T) onData, String label) {
      pending++;
      _subs.add(s.listen(
        onData,
        onError: (Object e) {
          errors.add('$label : $e');
          emit();
        },
        onDone: () {
          pending--;
          emit();
          if (pending == 0 && !out.isClosed) out.close();
        },
      ));
    }

    out = StreamController<DiscoverySnapshot>(
      onListen: () {
        if (opt.useSadp) {
          track((sadp ?? SadpDiscovery(timeout: opt.multicastTimeout)).discover(), add, 'SADP');
        }
        if (opt.useOnvifMulticast) {
          track((ws ?? WsDiscovery(timeout: opt.multicastTimeout)).discover(), add, 'ONVIF');
        }
        if (opt.ranges.isNotEmpty) {
          final scanner = _activeScanner = this.scanner ?? RangeScanner();
          track(scanner.scan(opt.ranges), (ScanEvent e) {
            switch (e) {
              case ScanProgress():
                progress = e;
                emit();
              case ScanFound(:final camera):
                add(camera);
            }
          }, 'Scan');
        }
        if (pending == 0) {
          emit();
          out.close();
        }
      },
      onCancel: cancel,
    );
    return out.stream;
  }
}

int ipToIntSafe(String ip) {
  try {
    return ipToInt(ip);
  } on FormatException {
    return 0;
  }
}

/// Façade de configuration : choisit ISAPI (Hikvision et OEM) ou ONVIF.
class CameraConfigurator {
  CameraConfigurator(this.camera, {required this.username, required this.password, ManagementProtocol? protocol})
      : protocol = protocol ??
            (camera.protocols.contains(ManagementProtocol.isapi) ||
                    (camera.vendor == Vendor.hikvision && !camera.protocols.contains(ManagementProtocol.onvif))
                ? ManagementProtocol.isapi
                : ManagementProtocol.onvif);

  final DiscoveredCamera camera;
  final String username;
  final String password;
  final ManagementProtocol protocol;

  HikvisionIsapiClient? _isapi;
  OnvifClient? _onvif;

  HikvisionIsapiClient get isapi => _isapi ??= HikvisionIsapiClient.connect(camera.baseUri,
      username: username, password: password);

  OnvifClient get onvif => _onvif ??= OnvifClient(
        deviceServiceUri: camera.onvifXAddrs.map(Uri.tryParse).whereType<Uri>().firstOrNull ??
            OnvifClient.defaultServiceUri(camera.ip, port: camera.httpPort ?? 80),
        username: username,
        password: password,
      );

  void close() {
    _isapi?.close();
    _onvif?.close();
  }

  /// Vérifie les identifiants et complète les infos de [camera].
  Future<void> refreshInfo() async {
    if (protocol == ManagementProtocol.isapi) {
      final i = await isapi.deviceInfo();
      camera
        ..model = i.model ?? camera.model
        ..serialNumber = i.serialNumber ?? camera.serialNumber
        ..mac = i.macAddress ?? camera.mac
        ..firmware = i.firmwareVersion ?? camera.firmware
        ..name = i.deviceName ?? camera.name;
      if (camera.vendor == Vendor.unknown) camera.vendor = i.vendor;
    } else {
      final i = await onvif.deviceInfo();
      camera
        ..model = i.model ?? camera.model
        ..serialNumber = i.serialNumber ?? camera.serialNumber
        ..firmware = i.firmwareVersion ?? camera.firmware;
      if (camera.vendor == Vendor.unknown || camera.vendor == Vendor.onvifGeneric) camera.vendor = i.vendor;
    }
  }

  Future<NetworkConfig> getNetwork() async {
    if (protocol == ManagementProtocol.isapi) return isapi.getNetwork();
    final ifaces = await onvif.networkInterfaces();
    if (ifaces.isEmpty) throw CameraException('Aucune interface réseau');
    final i = ifaces.first;
    return NetworkConfig(
      ip: i.ip ?? camera.ip,
      subnetMask: NetworkConfig.prefixToMask(i.prefixLength ?? 24),
      gateway: await onvif.defaultGateway(),
      dhcp: i.dhcp,
    );
  }

  /// Aperçu de l'image (ISAPI uniquement) ; `null` si indisponible.
  Future<List<int>?> snapshot() async {
    if (protocol != ManagementProtocol.isapi) return null;
    try {
      return await isapi.snapshot();
    } on CameraException {
      return null;
    }
  }

  /// Retourne `true` si un redémarrage est nécessaire pour appliquer.
  Future<bool> setNetwork(NetworkConfig cfg) async {
    if (protocol == ManagementProtocol.isapi) return (await isapi.setNetwork(cfg)).rebootRequired;
    return onvif.setNetwork(cfg);
  }

  Future<void> changePassword(String newPassword, {String? user}) async {
    if (protocol == ManagementProtocol.isapi) {
      await isapi.changePassword(newPassword: newPassword, currentPassword: password, userName: user ?? username);
    } else {
      await onvif.setUserPassword(user ?? username, newPassword);
    }
  }

  Future<void> setName(String name) async {
    if (protocol == ManagementProtocol.isapi) {
      await isapi.setDeviceName(name);
    } else {
      await onvif.setHostname(name);
    }
  }

  Future<void> setNtp(String server) async {
    if (protocol == ManagementProtocol.isapi) {
      await isapi.setNtp(NtpConfig(server: server));
    } else {
      await onvif.setNtp(server);
    }
  }

  Future<void> reboot() async {
    if (protocol == ManagementProtocol.isapi) {
      await isapi.reboot();
    } else {
      await onvif.reboot();
    }
  }
}
