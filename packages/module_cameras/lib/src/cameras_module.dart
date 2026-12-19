import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';

import 'discovery_controller.dart';
import 'discovery_page.dart';

class CamerasModule extends DashModule {
  CamerasModule({DiscoveryController? controller}) : controller = controller ?? DiscoveryController();

  /// Conservé entre les changements d'onglet pour garder les résultats.
  final DiscoveryController controller;

  @override
  String get id => 'cameras';
  @override
  String get title => 'Caméras';
  @override
  String get description =>
      'Détecter et reconfigurer les caméras Hikvision et Honeywell sur n\'importe quelle plage réseau.';
  @override
  IconData get icon => Icons.videocam_outlined;

  @override
  Color get accent => const Color(0xFF8B5CF6);

  @override
  Widget buildPage(BuildContext context) => DiscoveryPage(controller: controller);
}
