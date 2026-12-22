import 'package:dash_core/dash_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_ie/web_ie.dart';

import 'web_page.dart';

class WebModule extends DashModule {
  WebModule({WebOpener? opener, this.devices}) : opener = opener ?? WebOpener();

  final WebOpener opener;

  /// Appareils enregistrés dans les projets.
  final WebDeviceSource? devices;

  @override
  String get id => 'web';
  @override
  String get title => 'Navigateur IE';
  @override
  String get description => 'Ouvrir l\'interface web des vieilles caméras et contrôleurs d\'accès.';
  @override
  IconData get icon => Icons.language;

  @override
  Color get accent => const Color(0xFF0891B2);

  @override
  String get shortDescription => 'Interface web des vieux appareils.';

  @override
  String get actionLabel => 'Ouvrir une adresse';

  @override
  bool get isAvailable => !kIsWeb && IeBrowser.isSupported;

  @override
  Widget buildPage(BuildContext context) => WebPage(opener: opener, devices: devices);
}
