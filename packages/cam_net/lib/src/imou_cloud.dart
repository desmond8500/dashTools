import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'http_auth.dart';

/// Serveur Imou Open Platform : celui de la région où le compte a été créé.
enum ImouRegion {
  europe('Europe', 'openapi-fk.easy4ip.com'),
  asia('Asie, Afrique, Océanie', 'openapi-sg.easy4ip.com'),
  america('Amériques', 'openapi-or.easy4ip.com'),
  china('Chine', 'openapi.lechange.cn');

  const ImouRegion(this.label, this.host);
  final String label;
  final String host;

  static ImouRegion parse(Object? name) => values.firstWhere((r) => r.name == name, orElse: () => europe);
}

/// Application créée sur open.imoulife.com.
class ImouCredentials {
  const ImouCredentials({required this.appId, required this.appSecret, this.region = ImouRegion.europe});
  final String appId;
  final String appSecret;
  final ImouRegion region;
}

enum ImouStatus {
  online('En ligne'),
  sleep('En veille'),
  offline('Hors ligne'),
  other('État inconnu');

  const ImouStatus(this.label);
  final String label;

  static ImouStatus parse(Object? s) => switch ('$s'.toLowerCase()) {
        'online' || '1' => online,
        'sleep' || 'dormant' || '4' => sleep,
        'offline' || '0' => offline,
        _ => other,
      };
}

/// Une image possible : appareil du compte, et canal pour ceux qui en ont plusieurs.
class ImouCloudCamera {
  const ImouCloudCamera({
    required this.deviceId,
    required this.name,
    this.channelId = '0',
    this.model = '',
    this.status = ImouStatus.other,
  });

  /// Numéro de série.
  final String deviceId;
  final String channelId;
  final String name;
  final String model;
  final ImouStatus status;
}

class ImouCloudException extends CameraException {
  ImouCloudException(super.message, {this.code});

  /// Code Imou (`DV1030`...).
  final String? code;
}

/// Client de l'API Imou Open Platform, seul accès aux caméras sur batterie :
/// elles dorment et n'ont en général ni ONVIF ni accès web.
///
/// Chaque appel compte dans le quota mensuel du compte : rien n'est relevé en boucle.
class ImouCloudClient {
  /// [baseUri] et [pause] sont injectables pour les tests.
  ImouCloudClient(this.credentials, {Uri? baseUri, Future<void> Function(Duration)? pause})
      : _base = baseUri ?? Uri.https(credentials.region.host),
        _pause = pause ?? Future<void>.delayed;

  final ImouCredentials credentials;
  final Future<void> Function(Duration) _pause;
  Uri _base;
  String? _token;
  CameraHttpClient? _http;

  static const _timeout = Duration(seconds: 20);
  static const _wakeTime = Duration(seconds: 5);
  static const _pageSize = 50;

  /// L'appareil dort ou finit de se réveiller.
  static const _asleepCodes = {'DV1030', 'DV1007', 'DV1026'};

  void close() => _http?.close();

  /// Caméras du compte, partagées comprises selon ce que renvoie Imou.
  Future<List<ImouCloudCamera>> cameras() async {
    final out = <ImouCloudCamera>[];
    for (var page = 1;; page++) {
      final data = await _call('v2/device.detail.page', {'page': page, 'pageSize': _pageSize});
      final devices = [...((data['deviceList'] as List?) ?? const []).whereType<Map<String, Object?>>()];
      for (final d in devices) {
        final id = _text(d['deviceId']);
        if (id.isEmpty) continue;
        final name = _text(d['deviceName']).isEmpty ? id : _text(d['deviceName']);
        final channels = [...((d['channelList'] as List?) ?? const []).whereType<Map<String, Object?>>()];
        ImouCloudCamera camera(String channel, String name) => ImouCloudCamera(
              deviceId: id,
              channelId: channel,
              name: name,
              model: _text(d['deviceModel']),
              status: ImouStatus.parse(d['deviceStatus']),
            );
        if (channels.length <= 1) {
          final channel = channels.isEmpty ? '' : _text(channels.single['channelId']);
          out.add(camera(channel.isEmpty ? '0' : channel, name));
        } else {
          for (final c in channels) {
            final channel = _text(c['channelId']);
            final label = _text(c['channelName']).isEmpty ? 'canal $channel' : _text(c['channelName']);
            out.add(camera(channel, '$name · $label'));
          }
        }
      }
      if (devices.length < _pageSize) return out;
    }
  }

  /// Réveille [camera] si besoin et lui demande une nouvelle photo (JPEG).
  Future<List<int>> snapshot(ImouCloudCamera camera) async {
    if (camera.status == ImouStatus.sleep) await _wake(camera);
    final params = {'deviceId': camera.deviceId, 'channelId': camera.channelId};
    Map<String, Object?> data;
    try {
      data = await _call('setDeviceSnapEnhanced', params);
    } on ImouCloudException catch (e) {
      // Rendormie depuis la lecture de la liste : une seule relance, après réveil.
      if (!_asleepCodes.contains(e.code)) rethrow;
      await _wake(camera);
      data = await _call('setDeviceSnapEnhanced', params);
    }
    final url = Uri.tryParse(_text(data['url']));
    if (url == null || !url.hasAuthority) throw ImouCloudException('Imou n\'a pas renvoyé d\'image');
    return _download(url);
  }

  /// Sans effet si l'appareil refuse : la demande de photo dira pourquoi.
  Future<void> _wake(ImouCloudCamera camera) async {
    try {
      await _call('setDeviceCameraStatus', {
        'deviceId': camera.deviceId,
        'channelId': camera.channelId,
        'enableType': 'closeDormant',
        'enable': true,
      });
    } on ImouCloudException {
      // Certains modèles se réveillent d'eux-mêmes à la demande de photo.
    }
    await _pause(_wakeTime);
  }

  /// L'adresse est donnée avant que la photo n'y soit déposée.
  Future<List<int>> _download(Uri url) async {
    final http = CameraHttpClient(baseUri: url, timeout: _timeout, allowSelfSigned: false);
    try {
      for (var i = 0; i < 6; i++) {
        await _pause(const Duration(milliseconds: 1500));
        final r = await http.get('$url');
        if (!r.ok || r.bytes.isEmpty) continue;
        final b = r.bytes;
        final jpeg = b.length > 2 && b[0] == 0xFF && b[1] == 0xD8;
        final png = b.length > 4 && b[0] == 0x89 && b[1] == 0x50;
        if (jpeg || png) return b;
        throw ImouCloudException('Image illisible : elle est sans doute chiffrée. '
            'Vérifiez le chiffrement vidéo de cette caméra dans Imou Life');
      }
      throw ImouCloudException('La caméra n\'a pas envoyé de photo à temps. Réessayez');
    } finally {
      http.close();
    }
  }

  Future<Map<String, Object?>> _call(String api, Map<String, Object?> params) async {
    if (_token == null) await _login();
    try {
      return await _post(api, {...params, 'token': _token});
    } on ImouCloudException catch (e) {
      if (e.code != 'TK1002') rethrow; // jeton expiré
      await _login();
      return _post(api, {...params, 'token': _token});
    }
  }

  Future<void> _login() async {
    final data = await _post('accessToken', const {});
    final token = _text(data['accessToken']);
    if (token.isEmpty) throw ImouCloudException('Réponse inattendue du cloud Imou');
    _token = token;
    // Imou peut renvoyer vers le serveur où se trouve vraiment le compte.
    final domain = _text(data['currentDomain']);
    final uri = Uri.tryParse(domain.contains('://') ? domain : 'https://$domain');
    if (domain.isEmpty || uri == null || uri.host.isEmpty) return;
    final next = Uri(scheme: _base.scheme, host: uri.host, port: uri.hasPort ? uri.port : null);
    if (next.authority == _base.authority) return;
    _base = next;
    _http?.close();
    _http = null;
  }

  Future<Map<String, Object?>> _post(String api, Map<String, Object?> params) async {
    final time = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final nonce = _random();
    final sign = md5.convert(utf8.encode('time:$time,nonce:$nonce,appSecret:${credentials.appSecret}')).toString();
    final http = _http ??= CameraHttpClient(baseUri: _base, timeout: _timeout, allowSelfSigned: false);
    final r = await http.post(
      '/openapi/$api',
      jsonEncode({
        'system': {'ver': '1.0', 'sign': sign, 'appId': credentials.appId, 'time': time, 'nonce': nonce},
        'params': params,
        'id': _random(),
      }),
      contentType: 'application/json',
    );
    if (!r.ok) throw ImouCloudException('Le cloud Imou a répondu par une erreur (HTTP ${r.statusCode})');
    Object? json;
    try {
      json = jsonDecode(r.body);
    } on FormatException {
      json = null;
    }
    final result = json is Map ? json['result'] : null;
    if (result is! Map) throw ImouCloudException('Réponse inattendue du cloud Imou');
    final code = _text(result['code']);
    if (code != '0') throw ImouCloudException(_message(code, _text(result['msg'])), code: code);
    final data = result['data'];
    return data is Map<String, Object?> ? data : const {};
  }

  static String _message(String code, String msg) => switch (code) {
        'SN1001' || 'SN1004' || 'OP1008' => 'App ID ou App Secret refusé. Vérifiez aussi la région',
        'OP1009' => 'Ce compte n\'a pas accès à cette fonction ou à cette caméra',
        'OP1013' => 'Quota mensuel de requêtes Imou épuisé',
        'DV1007' => 'Caméra hors ligne',
        'DV1026' || 'DV1030' => 'La caméra dort encore. Réessayez dans quelques secondes',
        _ => 'Cloud Imou : $msg ($code)',
      };

  static String _text(Object? v) => v?.toString().trim() ?? '';

  static String _random() {
    final r = Random.secure();
    return [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }
}
