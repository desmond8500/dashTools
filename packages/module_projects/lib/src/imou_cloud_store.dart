import 'package:cam_net/cam_net.dart';
import 'package:flutter/widgets.dart';
import 'package:module_cameras/module_cameras.dart';
import 'package:project_store/project_store.dart';

import 'projects_controller.dart';
import 'vault_dialogs.dart';

/// Compte cloud Imou gardé dans le coffre des projets (App Secret chiffré).
class ProjectImouCloudStore implements ImouCloudStore {
  ProjectImouCloudStore(this.controller);

  final ProjectsController controller;

  @override
  Future<void> load() async {
    await controller.load();
    if (!controller.loaded) throw CameraException(controller.error ?? 'Projets indisponibles');
  }

  @override
  bool get saved => controller.imouCloud != null;

  @override
  Future<ImouCredentials?> read(BuildContext context) async {
    if (!saved || !await ensureUnlocked(context, controller)) return null;
    final account = controller.imouCloud; // relu : le coffre a pu être réinitialisé
    if (account == null) return null;
    return ImouCredentials(
      appId: account.appId,
      appSecret: await controller.decryptSecret(account.secret, CloudAccount.context),
      region: ImouRegion.parse(account.region),
    );
  }

  @override
  Future<bool> write(BuildContext context, ImouCredentials c) async {
    if (!await ensureUnlocked(context, controller)) return false;
    final secret = await controller.encrypt(c.appSecret, CloudAccount.context);
    await controller.saveImouCloud(CloudAccount(appId: c.appId, region: c.region.name, secret: secret));
    return true;
  }

  @override
  Future<void> forget() => controller.saveImouCloud(null);
}
