import 'package:dash_core/dash_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_ie/web_ie.dart';

import 'camera_registry.dart';
import 'discovery_controller.dart';
import 'discovery_page.dart';
import 'imou_cloud_page.dart';

class CamerasModule extends DashModule {
  CamerasModule({DiscoveryController? controller, this.registry, this.imouCloud, this.web, DashPrefs? prefs})
    : controller = controller ?? DiscoveryController(),
      prefs = prefs ?? DashPrefs();

  /// Conservé entre les changements d'onglet pour garder les résultats.
  final DiscoveryController controller;

  /// Enregistrement dans les projets ; boutons masqués si `null`.
  final CameraRegistry? registry;

  /// Compte cloud Imou ; accès au cloud masqué si `null`.
  final ImouCloudStore? imouCloud;

  /// Navigateur IE pour l'interface web de la caméra ; bouton masqué si `null`.
  final WebOpener? web;

  /// Panneaux réduits de la page.
  final DashPrefs prefs;

  @override
  String get id => 'cameras';
  @override
  String get title => 'Caméras';
  @override
  String get description => 'Détecter et configurer les caméras Hikvision, Honeywell, Dahua et Imou.';
  @override
  IconData get icon => Icons.videocam_outlined;

  @override
  Color get accent => const Color(0xFF10B981);

  @override
  String get shortDescription => 'Détecter et configurer les caméras IP.';

  @override
  String get actionLabel => 'Rechercher des caméras';

  @override
  ImageProvider get illustration => const AssetImage('assets/illustration.png', package: 'module_cameras');

  @override
  Widget buildPage(BuildContext context) =>
      DiscoveryPage(controller: controller, registry: registry, imouCloud: imouCloud, web: web, prefs: prefs);
}
