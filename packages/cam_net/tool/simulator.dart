// Lance des caméras Hikvision simulées sur le port 8080 (admin / Initial123).
//
//   cd packages/cam_net && dart run tool/simulator.dart       # 1 caméra : 127.0.0.1
//   cd packages/cam_net && dart run tool/simulator.dart 4     # 4 caméras : 127.0.0.1 à 127.0.0.4 (Linux)
//
// Dans DashTools, scanner la plage « 127.0.0.1-4 » : les caméras apparaissent
// et peuvent être reconfigurées (ISAPI ou ONVIF) sans matériel réel.
// Sous Windows et macOS, seule 127.0.0.1 est disponible par défaut.
import 'package:cam_net/simulator.dart';

Future<void> main(List<String> args) async {
  final count = args.isEmpty ? 1 : int.parse(args.first);
  for (var i = 1; i <= count; i++) {
    final cam = await FakeCamera.start(port: 8080, host: '127.0.0.$i');
    cam.deviceName = 'Caméra simulée $i';
    print('Caméra simulée sur http://127.0.0.$i:${cam.port} (admin / ${cam.password})');
  }
  print('Ctrl+C pour arrêter.');
}
