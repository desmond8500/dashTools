import 'dart:io';

import 'package:dash_core/dash_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'network_controller.dart';
import 'network_page.dart';

class NetworkModule extends DashModule {
  NetworkModule({NetworkController? controller}) : controller = controller ?? NetworkController();

  /// Conservé entre les changements d'onglet.
  final NetworkController controller;

  @override
  String get id => 'network';
  @override
  String get title => 'Réseau';
  @override
  String get description => 'Modifier l\'adresse IP, le DHCP et les profils réseau.';
  @override
  IconData get icon => Icons.lan_outlined;

  @override
  Color get accent => const Color(0xFF3B82F6);

  @override
  String get shortDescription => 'Gérer les adresses IP et le DHCP.';

  @override
  String get actionLabel => 'Gérer le réseau';

  @override
  ImageProvider get illustration => const AssetImage('assets/illustration.png', package: 'module_network');

  /// Un mobile ne permet pas de modifier ses cartes réseau.
  @override
  bool get isAvailable => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  @override
  Widget buildPage(BuildContext context) => NetworkPage(controller: controller);
}
