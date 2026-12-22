import 'package:cam_net/cam_net.dart';
import 'package:cam_net/simulator.dart';
import 'package:test/test.dart';

void main() {
  late FakeImouCloud cloud;
  late ImouCloudClient client;
  final pauses = <Duration>[];

  ImouCloudClient connect({String secret = FakeImouCloud.appSecret}) => ImouCloudClient(
        ImouCredentials(appId: FakeImouCloud.appId, appSecret: secret),
        baseUri: cloud.uri,
        pause: (d) async => pauses.add(d),
      );

  setUp(() async {
    pauses.clear();
    cloud = await FakeImouCloud.start();
    client = connect();
  });
  tearDown(() async {
    client.close();
    await cloud.close();
  });

  Matcher fails(String text) =>
      throwsA(isA<ImouCloudException>().having((e) => e.message, 'message', contains(text)));

  test('liste : état, et une entrée par canal', () async {
    final list = await client.cameras();
    expect([for (final c in list) (c.deviceId, c.channelId, c.name, c.status)], [
      ('BAT0001', '0', 'Portail', ImouStatus.sleep),
      ('DUAL002', '0', 'Jardin · Fixe', ImouStatus.online),
      ('DUAL002', '1', 'Jardin · Mobile', ImouStatus.online),
      ('OFF0003', '0', 'Garage', ImouStatus.offline),
    ]);
  });

  test('caméra en veille : réveil puis photo', () async {
    final cam = (await client.cameras()).first;
    expect(await client.snapshot(cam), FakeCamera.testPattern());
    expect(cloud.calls, ['accessToken', 'v2/device.detail.page', 'setDeviceCameraStatus', 'setDeviceSnapEnhanced']);
    expect(pauses.first, const Duration(seconds: 5));
  });

  test('rendormie depuis la liste : réveil après le refus', () async {
    cloud.staleStatus = true;
    final cam = (await client.cameras()).first;
    expect(cam.status, ImouStatus.online);
    expect(await client.snapshot(cam), FakeCamera.testPattern());
    expect(cloud.calls.where((c) => c == 'setDeviceSnapEnhanced'), hasLength(2));
  });

  test('jeton expiré : renouvelé une fois', () async {
    cloud.expireFirstToken = true;
    expect(await client.cameras(), hasLength(4));
  });

  test('erreurs : secret refusé, hors ligne, image chiffrée', () async {
    final bad = connect(secret: 'faux');
    await expectLater(bad.cameras(), fails('App Secret refusé'));
    bad.close();
    final list = await client.cameras();
    await expectLater(client.snapshot(list.last), fails('hors ligne'));
    cloud.encrypted = true;
    await expectLater(client.snapshot(list[1]), fails('chiffrée'));
  });
}
