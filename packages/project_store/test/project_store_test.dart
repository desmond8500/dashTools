import 'dart:convert';
import 'dart:io';

import 'package:project_store/project_store.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('projects'));
  tearDown(() => dir.delete(recursive: true));

  test('coffre : chiffrer, rouvrir, refuser un mauvais mot de passe maître', () async {
    final vault = await Vault.create('maître-123');
    final secret = await vault.encrypt('Caméra&éà#1', 'dev1');
    expect(await vault.decrypt(secret, 'dev1'), 'Caméra&éà#1');

    final header = VaultHeader.fromJson(jsonDecode(jsonEncode(vault.header.toJson())))!;
    expect(await (await Vault.unlock(header, 'maître-123')).decrypt(secret, 'dev1'), 'Caméra&éà#1');
    await expectLater(Vault.unlock(header, 'maître-124'), throwsA(isA<WrongMasterPassword>()));
  });

  test('un secret recopié sur un autre appareil ne se déchiffre pas', () async {
    final vault = await Vault.create('maître-123');
    final secret = await vault.encrypt('abc', 'dev1');
    await expectLater(vault.decrypt(secret, 'dev2'), throwsA(anything));
  });

  test('changer le mot de passe maître garde les secrets lisibles', () async {
    final vault = await Vault.create('ancien-mdp');
    final secret = await vault.encrypt('abc', 'dev1');
    final changed = await vault.changeMaster('nouveau-mdp');
    expect(await (await Vault.unlock(changed.header, 'nouveau-mdp')).decrypt(secret, 'dev1'), 'abc');
    await expectLater(Vault.unlock(changed.header, 'ancien-mdp'), throwsA(isA<WrongMasterPassword>()));
  });

  test('fichier : aller-retour complet, sans mot de passe en clair', () async {
    final file = ProjectFile(File('${dir.path}/sous/projects.json'));
    expect((await file.load()).projects, isEmpty);
    final vault = await Vault.create('maître-123');
    final device = SavedDevice(
      id: 'd1',
      projectId: 'p2',
      name: 'Entrée',
      kind: DeviceKind.camera,
      brand: 'Dahua',
      model: 'IPC-HFW2431S',
      serialNumber: 'SN1',
      mac: 'aa:bb:cc:00:11:22',
      firmware: '2.8',
      location: 'Hall',
      ip: '192.168.1.10',
      subnetMask: '255.255.255.0',
      gateway: '192.168.1.1',
      dhcp: true,
      httpPort: 80,
      httpsPort: 443,
      sdkPort: 37777,
      rtspPort: 554,
      protocol: 'dahuaCgi',
      onvifUrl: 'http://192.168.1.10/onvif/device_service',
      username: 'admin',
      password: await vault.encrypt('TopSecret99', 'd1'),
      notes: 'note',
      extras: const {'VLAN': '20'},
    );
    final data = ProjectData(
      vault: vault.header,
      projects: const [
        Project(id: 'p1', name: 'Hôtel', notes: 'Client X'),
        Project(id: 'p2', name: 'Étage 1', parentId: 'p1'),
      ],
      devices: [device],
      imouCloud: CloudAccount(
        appId: 'lc1',
        region: 'europe',
        secret: await vault.encrypt('CloudSecret77', CloudAccount.context),
      ),
    );
    await Future.wait([file.save(const ProjectData()), file.save(data)]);
    final text = await file.file.readAsString();
    expect(text, isNot(contains('TopSecret99')));
    expect(text, isNot(contains('CloudSecret77')));
    expect(text, isNot(contains('maître-123')));
    final back = await file.load();
    expect(jsonEncode(back.toJson()), jsonEncode(data.toJson()));
    final again = await Vault.unlock(back.vault!, 'maître-123');
    expect(await again.decrypt(back.devices.single.password!, 'd1'), 'TopSecret99');
    expect(await again.decrypt(back.imouCloud!.secret, CloudAccount.context), 'CloudSecret77');
  });

  test('fichier abîmé ou plus récent : erreur, pas de liste vide', () async {
    final f = File('${dir.path}/projects.json');
    await f.writeAsString('{"version": 1, "proj');
    await expectLater(ProjectFile(f).load(), throwsFormatException);
    await f.writeAsString('{"version": 99}');
    await expectLater(ProjectFile(f).load(), throwsFormatException);
  });

  test('même appareil : MAC, puis série, puis IP', () {
    const d = SavedDevice(id: '1', projectId: 'p', name: '', mac: 'AA-BB-CC-00-11-22', ip: '10.0.0.1');
    expect(d.sameDeviceAs(mac: 'aa:bb:cc:00:11:22', ip: '10.0.0.9'), isTrue);
    expect(d.sameDeviceAs(mac: 'aa:bb:cc:00:11:23', ip: '10.0.0.1'), isFalse);
    expect(d.sameDeviceAs(ip: '10.0.0.1'), isTrue);
    expect(d.sameDeviceAs(), isFalse);
  });

  test('recherche', () {
    const d = SavedDevice(id: '1', projectId: 'p', name: 'Entrée', brand: 'Imou', extras: {'VLAN': '20'});
    expect(d.matches('imou entrée'), isTrue);
    expect(d.matches('vlan'), isTrue);
    expect(d.matches('dahua'), isFalse);
  });
}
