import 'dart:async';

import 'dahua_cgi.dart';
import 'dahua_discovery.dart';
import 'hikvision_isapi.dart';
import 'http_auth.dart';
import 'ip_range.dart';
import 'models.dart';
import 'onvif.dart';
import 'ptz.dart';
import 'range_scanner.dart';
import 'sadp.dart';
import 'ws_discovery.dart';

/// Options d'une recherche.
class DiscoveryOptions {
  const DiscoveryOptions({
    this.useSadp = true,
    this.useOnvifMulticast = true,
    this.useDahua = true,
    this.ranges = const [],
    this.vendors = const {Vendor.hikvision, Vendor.honeywell, Vendor.dahua, Vendor.imou},
    this.showOtherOnvif = true,
    this.multicastTimeout = const Duration(seconds: 3),
  });

  final bool useSadp;
  final bool useOnvifMulticast;

  /// Recherche DHDiscover (Dahua et Imou) sur le réseau local.
  final bool useDahua;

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

/// Lance en parallèle SADP, WS-Discovery, DHDiscover et le scan de plages, et fusionne
/// les résultats (par MAC, sinon par IP).
class DiscoveryService {
  /// Les sources peuvent être injectées (tests) ; sinon créées avec les options.
  DiscoveryService({this.sadp, this.ws, this.dahua, this.scanner});

  final SadpDiscovery? sadp;
  final WsDiscovery? ws;
  final DahuaDiscovery? dahua;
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
        if (opt.useDahua) {
          track((dahua ?? DahuaDiscovery(timeout: opt.multicastTimeout)).discover(), add, 'Dahua');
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

/// Façade de configuration : ISAPI (Hikvision et OEM), CGI (Dahua) ou ONVIF.
class CameraConfigurator {
  /// Sans [protocol], il est choisi selon la caméra (voir [defaultProtocol]).
  CameraConfigurator(this.camera, {required this.username, required this.password, ManagementProtocol? protocol})
      : _protocol = protocol ?? defaultProtocol(camera),
        _automatic = protocol == null;

  final DiscoveredCamera camera;
  final String username;
  final String password;
  final bool _automatic;
  ManagementProtocol _protocol;

  ManagementProtocol get protocol => _protocol;

  static ManagementProtocol defaultProtocol(DiscoveredCamera camera) {
    final p = camera.protocols;
    final onvif = p.contains(ManagementProtocol.onvif);
    if (p.contains(ManagementProtocol.isapi) || (camera.vendor == Vendor.hikvision && !onvif)) {
      return ManagementProtocol.isapi;
    }
    // Imou : API CGI partielle selon les modèles, ONVIF d'abord s'il est annoncé.
    if (camera.vendor == Vendor.imou && onvif) return ManagementProtocol.onvif;
    if (p.contains(ManagementProtocol.dahuaCgi) || camera.vendor.isDahuaFamily) return ManagementProtocol.dahuaCgi;
    return ManagementProtocol.onvif;
  }

  HikvisionIsapiClient? _isapi;
  DahuaCgiClient? _dahua;
  OnvifClient? _onvif;

  HikvisionIsapiClient get isapi => _isapi ??= HikvisionIsapiClient.connect(camera.baseUri,
      username: username, password: password);

  DahuaCgiClient get dahua => _dahua ??= DahuaCgiClient.connect(camera.baseUri,
      username: username, password: password);

  OnvifClient get onvif => _onvif ??= OnvifClient(
        deviceServiceUri: camera.onvifXAddrs.map(Uri.tryParse).whereType<Uri>().firstOrNull ??
            OnvifClient.defaultServiceUri(camera.ip, port: camera.httpPort ?? 80),
        username: username,
        password: password,
      );

  PtzController? _ptz;

  /// Commande PTZ ; `null` si la caméra n'est pas motorisée (ou ne le dit pas).
  Future<PtzController?> ptz() async {
    if (_ptz != null) return _ptz;
    try {
      final driver = await switch (_protocol) {
        ManagementProtocol.isapi => IsapiPtz.detect(isapi),
        ManagementProtocol.dahuaCgi => DahuaPtz.detect(dahua),
        ManagementProtocol.onvif => OnvifPtz.detect(onvif),
      };
      return driver == null ? null : _ptz = PtzController(driver);
    } on CameraException {
      return null;
    }
  }

  /// Ferme les connexions, après avoir arrêté un éventuel mouvement PTZ.
  void close() {
    final ptz = _ptz;
    if (ptz == null) return _closeClients();
    ptz.onError = null;
    ptz.stop().whenComplete(_closeClients);
  }

  void _closeClients() {
    _isapi?.close();
    _dahua?.close();
    _onvif?.close();
  }

  /// Vérifie les identifiants et complète les infos de [camera].
  Future<void> refreshInfo() async {
    try {
      await _refreshInfo();
    } on CameraException catch (e) {
      // Dahua / Imou : si l'interface choisie est absente, essayer l'autre. Jamais après un refus
      // d'identifiants : ces caméras verrouillent le compte après quelques échecs.
      if (!_automatic || !camera.vendor.isDahuaFamily || e.isAuthError) rethrow;
      final first = _protocol;
      _protocol = first == ManagementProtocol.onvif ? ManagementProtocol.dahuaCgi : ManagementProtocol.onvif;
      try {
        await _refreshInfo();
      } on CameraException catch (second) {
        _protocol = first;
        if (second.isAuthError) rethrow;
        throw e;
      }
    }
  }

  Future<void> _refreshInfo() async {
    switch (_protocol) {
      case ManagementProtocol.isapi:
        final i = await isapi.deviceInfo();
        camera
          ..model = i.model ?? camera.model
          ..serialNumber = i.serialNumber ?? camera.serialNumber
          ..mac = i.macAddress ?? camera.mac
          ..firmware = i.firmwareVersion ?? camera.firmware
          ..name = i.deviceName ?? camera.name;
        if (camera.vendor == Vendor.unknown) camera.vendor = i.vendor;
      case ManagementProtocol.dahuaCgi:
        final i = await dahua.deviceInfo();
        camera
          ..model = i.model ?? camera.model
          ..serialNumber = i.serialNumber ?? camera.serialNumber
          ..mac = i.mac ?? camera.mac
          ..firmware = i.firmwareVersion ?? camera.firmware
          ..name = i.name ?? camera.name;
        _refineVendor(i.vendor);
      case ManagementProtocol.onvif:
        final i = await onvif.deviceInfo();
        camera
          ..model = i.model ?? camera.model
          ..serialNumber = i.serialNumber ?? camera.serialNumber
          ..firmware = i.firmwareVersion ?? camera.firmware;
        _refineVendor(i.vendor);
        if (camera.displayName == null) {
          try {
            camera.name = await onvif.hostname() ?? camera.name;
          } on CameraException {
            // Facultatif.
          }
        }
    }
  }

  void _refineVendor(Vendor v) {
    if (camera.vendor == Vendor.unknown ||
        camera.vendor == Vendor.onvifGeneric ||
        (camera.vendor == Vendor.dahua && v == Vendor.imou)) {
      camera.vendor = v;
    }
  }

  Future<NetworkConfig> getNetwork() async {
    switch (_protocol) {
      case ManagementProtocol.isapi:
        return isapi.getNetwork();
      case ManagementProtocol.dahuaCgi:
        return dahua.getNetwork();
      case ManagementProtocol.onvif:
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
  }

  Future<Uri?>? _onvifSnapshotUri;

  /// Aperçu de l'image ; `null` si indisponible.
  Future<List<int>?> snapshot() async {
    switch (_protocol) {
      case ManagementProtocol.isapi:
        return _imageOrNull(isapi.snapshot);
      case ManagementProtocol.dahuaCgi:
        return _imageOrNull(dahua.snapshot);
      case ManagementProtocol.onvif:
        final image = await _imageOrNull(() async {
          final uri = await (_onvifSnapshotUri ??= onvif.snapshotUri());
          return uri == null ? null : onvif.snapshot(uri);
        });
        // Beaucoup d'Imou servent aussi `snapshot.cgi`, avec le même compte.
        return image ?? (camera.vendor.isDahuaFamily ? await _imageOrNull(dahua.snapshot) : null);
    }
  }

  static Future<List<int>?> _imageOrNull(Future<List<int>?> Function() load) async {
    try {
      return await load();
    } on CameraException {
      return null;
    }
  }

  /// Retourne `true` si un redémarrage est nécessaire pour appliquer.
  Future<bool> setNetwork(NetworkConfig cfg) async {
    switch (_protocol) {
      case ManagementProtocol.isapi:
        return (await isapi.setNetwork(cfg)).rebootRequired;
      case ManagementProtocol.dahuaCgi:
        await dahua.setNetwork(cfg);
        return false;
      case ManagementProtocol.onvif:
        return onvif.setNetwork(cfg);
    }
  }

  Future<void> changePassword(String newPassword, {String? user}) => switch (_protocol) {
        ManagementProtocol.isapi =>
          isapi.changePassword(newPassword: newPassword, currentPassword: password, userName: user ?? username),
        ManagementProtocol.dahuaCgi =>
          dahua.changePassword(newPassword: newPassword, currentPassword: password, userName: user ?? username),
        ManagementProtocol.onvif => onvif.setUserPassword(user ?? username, newPassword),
      };

  Future<void> setName(String name) => switch (_protocol) {
        ManagementProtocol.isapi => isapi.setDeviceName(name),
        ManagementProtocol.dahuaCgi => dahua.setDeviceName(name),
        ManagementProtocol.onvif => onvif.setHostname(name),
      };

  Future<void> setNtp(String server) => switch (_protocol) {
        ManagementProtocol.isapi => isapi.setNtp(NtpConfig(server: server)),
        ManagementProtocol.dahuaCgi => dahua.setNtp(NtpConfig(server: server)),
        ManagementProtocol.onvif => onvif.setNtp(server),
      };

  Future<void> reboot() => switch (_protocol) {
        ManagementProtocol.isapi => isapi.reboot(),
        ManagementProtocol.dahuaCgi => dahua.reboot(),
        ManagementProtocol.onvif => onvif.reboot(),
      };
}
