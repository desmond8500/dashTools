import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  int repeat = 2,
}) {
  late StreamController<(InternetAddress, String)> controller;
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
      final text = utf8.decode(dg.data, allowMalformed: true);
      if (text == payload) return; // notre propre sonde, renvoyée par le multicast loopback
      if (!controller.isClosed) controller.add((dg.address, text));
    });
    final bytes = utf8.encode(payload);
    for (var i = 0; i < repeat; i++) {
      for (final (addr, port) in targets) {
        try {
          s.send(bytes, addr, port);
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
