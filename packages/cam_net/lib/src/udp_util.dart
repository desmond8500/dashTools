import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Envoie [payload] vers [targets] puis collecte les réponses pendant [timeout].
///
/// Si [multicastGroup] est fourni, la socket tente de rejoindre ce groupe
/// (nécessaire pour SADP, dont les réponses sont elles-mêmes multicast).
Stream<(InternetAddress, String)> udpProbe({
  required String payload,
  required List<(InternetAddress, int)> targets,
  required Duration timeout,
  InternetAddress? multicastGroup,
  int bindPort = 0,
}) =>
    udpProbeBytes(
      payload: utf8.encode(payload),
      targets: targets,
      timeout: timeout,
      multicastGroup: multicastGroup,
      bindPort: bindPort,
    ).map((r) => (r.$1, utf8.decode(r.$2, allowMalformed: true)));

/// Variante binaire de [udpProbe].
Stream<(InternetAddress, Uint8List)> udpProbeBytes({
  required List<int> payload,
  required List<(InternetAddress, int)> targets,
  required Duration timeout,
  InternetAddress? multicastGroup,
  int bindPort = 0,
  int repeat = 2,
}) {
  late StreamController<(InternetAddress, Uint8List)> controller;
  RawDatagramSocket? socket;
  Timer? timer;

  Future<void> close() async {
    timer?.cancel();
    socket?.close();
    socket = null;
    if (!controller.isClosed) await controller.close();
  }

  Future<void> start() async {
    try {
      socket = await _bind(bindPort);
    } on SocketException catch (e) {
      controller.addError(e);
      await close();
      return;
    }
    final s = socket!;
    s.broadcastEnabled = true;
    if (multicastGroup != null) {
      try {
        s.multicastHops = 4;
        s.joinMulticast(multicastGroup);
      } on Object {
        // Pas de multicast sur cette interface (VPN, conteneur...) : on continue en envoi simple.
      }
    }
    s.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = s.receive();
      if (dg == null) return;
      if (_sameBytes(dg.data, payload)) return; // notre propre sonde, renvoyée par le multicast loopback
      if (!controller.isClosed) controller.add((dg.address, dg.data));
    });
    for (var i = 0; i < repeat; i++) {
      for (final (addr, port) in targets) {
        try {
          s.send(payload, addr, port);
        } on Object {
          // Destination injoignable : on ignore.
        }
      }
      if (i < repeat - 1) await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    timer = Timer(timeout, close);
  }

  controller = StreamController(onListen: start, onCancel: close);
  return controller.stream;
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<RawDatagramSocket> _bind(int port) async {
  if (port == 0) return RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    return await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      port,
      reuseAddress: true,
      reusePort: !Platform.isWindows && !Platform.isAndroid,
    );
  } on SocketException {
    // Port déjà pris (ex. client SADP officiel ouvert) : port éphémère.
    return RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  }
}
