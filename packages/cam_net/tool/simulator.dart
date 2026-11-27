// Lance une caméra Hikvision simulée sur http://127.0.0.1:8080 (admin / Initial123).
//
//   cd packages/cam_net && dart run tool/simulator.dart
//
// Dans DashTools, scanner la plage « 127.0.0.1 » : la caméra apparaît et
// peut être reconfigurée (ISAPI ou ONVIF) sans matériel réel.
import 'package:cam_net/simulator.dart';

Future<void> main() async {
  final cam = await FakeCamera.start(port: 8080);
  print('Caméra simulée sur http://127.0.0.1:${cam.port} (admin / ${cam.password}). Ctrl+C pour arrêter.');
}
