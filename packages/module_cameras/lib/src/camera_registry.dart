import 'package:cam_net/cam_net.dart';
import 'package:flutter/widgets.dart';

/// Enregistrement des caméras hors du module (projets DashTools).
abstract class CameraRegistry {
  /// Charge les appareils enregistrés ; [changes] prévient quand ils changent.
  Future<void> load();
  Listenable get changes;

  /// Nom sous lequel [camera] est enregistrée ; `null` si elle ne l'est pas.
  String? savedName(DiscoveredCamera camera);

  /// Propose d'enregistrer [cameras] ; [username] et [password] sont vides
  /// tant que la connexion n'a pas été vérifiée.
  Future<void> save(
    BuildContext context,
    List<DiscoveredCamera> cameras, {
    String username = '',
    String password = '',
    ManagementProtocol? protocol,
  });

  /// Le mot de passe de [camera] vient d'être changé sur l'appareil.
  Future<void> passwordChanged(BuildContext context, DiscoveredCamera camera, String username, String password);
}
