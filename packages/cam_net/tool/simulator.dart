// Lance des caméras simulées (la 3e est une Dahua, la 4e une Imou) sur le port 8080 (admin / Initial123).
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
    if (i == 3 || i == 4) {
      final cam = await FakeDahuaCamera.start(
          port: 8080, udpPort: 37810, host: '127.0.0.$i', model: i == 3 ? 'IPC-HFW2431S-S-S2' : 'IPC-C22E');
      print('${i == 3 ? 'Dahua' : 'Imou'} simulée sur http://127.0.0.$i:${cam.port} (admin / ${cam.password})');
      continue;
    }
    final cam = await FakeCamera.start(port: 8080, host: '127.0.0.$i');
    cam.deviceName = 'Caméra simulée $i';
    print('Caméra simulée sur http://127.0.0.$i:${cam.port} (admin / ${cam.password})');
  }
  print('Ctrl+C pour arrêter.');
}
