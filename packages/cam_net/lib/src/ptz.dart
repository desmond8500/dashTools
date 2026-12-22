import 'dart:async';

import 'package:xml/xml.dart';

import 'dahua_cgi.dart';
import 'hikvision_isapi.dart';
import 'http_auth.dart';
import 'onvif.dart';
import 'xml_util.dart';

/// Vitesse demandée sur chaque axe, de -1 à 1 (droite, haut et zoom avant positifs).
class PtzMove {
  const PtzMove({this.pan = 0, this.tilt = 0, this.zoom = 0});
  static const stop = PtzMove();

  final double pan;
  final double tilt;
  final double zoom;

  bool get isStop => pan == 0 && tilt == 0 && zoom == 0;

  @override
  bool operator ==(Object other) =>
      other is PtzMove && other.pan == pan && other.tilt == tilt && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(pan, tilt, zoom);
}

/// Position mémorisée dans la caméra.
class PtzPreset {
  const PtzPreset(this.id, this.name);

  /// Numéro (ISAPI, Dahua) ou jeton (ONVIF).
  final String id;
  final String name;
}

/// Commandes PTZ d'un protocole. [move] lance un mouvement continu, jusqu'à [PtzMove.stop].
abstract class PtzDriver {
  const PtzDriver({required this.panTilt, required this.zoom});

  final bool panTilt;
  final bool zoom;

  /// `false` si le protocole ne permet pas de choisir le nom d'une position.
  bool get namedPresets => true;

  Future<void> move(PtzMove m);
  Future<List<PtzPreset>> presets();
  Future<void> gotoPreset(PtzPreset p);

  /// Mémorise la position actuelle dans un emplacement libre.
  Future<void> addPreset(String name);
}

/// Envoie les commandes une par une, dans l'ordre : l'arrêt part toujours
/// après le départ, même si le bouton est relâché avant la réponse de la caméra.
class PtzController {
  PtzController(this.driver, {this.retryDelay = const Duration(milliseconds: 200)});

  final PtzDriver driver;
  final Duration retryDelay;

  /// Erreurs de mouvement (les autres commandes les lèvent directement).
  void Function(CameraException e)? onError;

  PtzMove _wanted = PtzMove.stop;
  PtzMove _sent = PtzMove.stop;
  Future<void>? _loop;

  void move(PtzMove m) {
    _wanted = m;
    if (_loop == null && _wanted != _sent) _loop = _run();
  }

  /// Arrête la caméra et attend que la commande soit passée.
  Future<void> stop() async {
    move(PtzMove.stop);
    await _loop;
  }

  Future<void> _run() async {
    var stopFailures = 0;
    var reported = false;
    while (_wanted != _sent) {
      final m = _wanted;
      try {
        await driver.move(m);
        _sent = m;
      } on CameraException catch (e) {
        if (!reported) onError?.call(e);
        reported = true;
        if (m.isStop) {
          // Une caméra qui continue de tourner est le pire cas : on insiste.
          if (++stopFailures >= 3) {
            _sent = m;
          } else {
            await Future<void>.delayed(retryDelay);
          }
        } else {
          // La caméra a pu recevoir l'ordre malgré l'erreur : on l'arrête.
          _sent = m;
          _wanted = PtzMove.stop;
        }
      }
    }
    _loop = null;
  }
}

/// ISAPI Hikvision : `/ISAPI/PTZCtrl/channels/1/...`.
class IsapiPtz extends PtzDriver {
  IsapiPtz(this.client, {required super.panTilt, required super.zoom});

  final HikvisionIsapiClient client;
  static const _root = '/ISAPI/PTZCtrl/channels/1';

  /// `null` si la caméra n'est pas motorisée.
  static Future<IsapiPtz?> detect(HikvisionIsapiClient client) async {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(await client.getXml('$_root/capabilities'));
    } on XmlException {
      return null;
    }
    bool has(String suffix) => doc.descendantElements.any((e) => e.localName.endsWith(suffix));
    final panTilt = has('PanTiltSpace') || has('PanTiltPositionSpace');
    final zoom = has('ZoomSpace') || has('ZoomPositionSpace');
    // Réponse sans détail : tout proposer plutôt que cacher les commandes d'une vraie PTZ.
    final unknown = !panTilt && !zoom;
    return IsapiPtz(client, panTilt: panTilt || unknown, zoom: zoom || unknown);
  }

  @override
  Future<void> move(PtzMove m) {
    int v(double x) => (x * 100).round();
    return client.putXml(
        '$_root/continuous',
        '<?xml version="1.0" encoding="UTF-8"?><PTZData><pan>${v(m.pan)}</pan><tilt>${v(m.tilt)}</tilt>'
        '<zoom>${v(m.zoom)}</zoom></PTZData>');
  }

  @override
  Future<List<PtzPreset>> presets() async {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(await client.getXml('$_root/presets'));
    } on XmlException {
      throw CameraException('Liste des positions illisible');
    }
    return [
      for (final e in doc.descendantElements.where((e) => e.localName == 'PTZPreset'))
        if (textAt(e, 'id') case final id? when textAt(e, 'enabled') != 'false')
          PtzPreset(id, textAt(e, 'presetName') ?? 'Position $id'),
    ];
  }

  @override
  Future<void> gotoPreset(PtzPreset p) => client.putXml('$_root/presets/${p.id}/goto', '');

  @override
  Future<void> addPreset(String name) async {
    // Les numéros 33 à 105 sont en partie réservés (essuie-glace, balayage, menu...).
    final id = _freeId(await presets(), [for (var i = 1; i <= 32; i++) i, for (var i = 106; i <= 255; i++) i]);
    await client.putXml(
        '$_root/presets/$id',
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<PTZPreset version="2.0" xmlns="http://www.hikvision.com/ver20/XMLSchema"><enabled>true</enabled>'
        '<id>$id</id><presetName>${xmlEscape(name)}</presetName></PTZPreset>');
  }
}

/// CGI Dahua / Imou : `ptz.cgi`.
class DahuaPtz extends PtzDriver {
  DahuaPtz(this.client, this.channel, {required super.panTilt, required super.zoom});

  final DahuaCgiClient client;

  /// Premier canal : 1 ou 0 selon les firmwares, voir [detect].
  final int channel;
  (String, int)? _active;

  static Future<DahuaPtz?> detect(DahuaCgiClient client) async {
    for (final channel in [1, 0]) {
      try {
        final caps = await client.query('ptz.cgi', 'getCurrentProtocolCaps', {'channel': '$channel'});
        if (caps.keys.any((k) => k.startsWith('caps.'))) {
          final panTilt = caps['caps.Pan'] == 'true' || caps['caps.Tilt'] == 'true';
          final zoom = caps['caps.Zoom'] == 'true';
          return panTilt || zoom ? DahuaPtz(client, channel, panTilt: panTilt, zoom: zoom) : null;
        }
      } on CameraException catch (e) {
        if (e.isAuthError || e.statusCode == null) rethrow;
      }
    }
    return null;
  }

  @override
  bool get namedPresets => false;

  @override
  Future<void> move(PtzMove m) async {
    final next = _code(m);
    final active = _active;
    if (active != null && active != next) {
      await _send('stop', active);
      _active = null;
    }
    if (next == null) return;
    _active = next; // Avant l'envoi : même sans réponse, il faudra l'arrêter.
    await _send('start', next);
  }

  static (String, int)? _code(PtzMove m) {
    if (m.isStop) return null;
    int speed(double v) => (v.abs() * 8).round().clamp(1, 8);
    if (m.zoom != 0) return (m.zoom > 0 ? 'ZoomTele' : 'ZoomWide', speed(m.zoom));
    final h = m.pan == 0 ? '' : (m.pan > 0 ? 'Right' : 'Left');
    final v = m.tilt == 0 ? '' : (m.tilt > 0 ? 'Up' : 'Down');
    return ('$h$v', speed(m.pan.abs() > m.tilt.abs() ? m.pan : m.tilt));
  }

  Future<void> _send(String action, (String, int) move) {
    final (code, speed) = move;
    // Les diagonales prennent la vitesse dans arg1 et arg2, les autres dans arg2.
    final diagonal = const {'LeftUp', 'RightUp', 'LeftDown', 'RightDown'}.contains(code);
    return _ptz(action, code, arg1: diagonal ? speed : 0, arg2: speed);
  }

  Future<void> _ptz(String action, String code, {int arg1 = 0, required int arg2}) => client.command(
      'ptz.cgi', action, {'channel': '$channel', 'code': code, 'arg1': '$arg1', 'arg2': '$arg2', 'arg3': '0'});

  @override
  Future<List<PtzPreset>> presets() async {
    final r = await client.query('ptz.cgi', 'getPresets', {'channel': '$channel'});
    return [
      for (final MapEntry(:key, :value) in r.entries)
        if (RegExp(r'^presets\[\d+\]\.Index$').hasMatch(key))
          PtzPreset(value, _nonEmpty(r[key.replaceFirst('.Index', '.Name')]) ?? 'Position $value'),
    ];
  }

  static String? _nonEmpty(String? s) => s == null || s.isEmpty ? null : s;

  @override
  Future<void> gotoPreset(PtzPreset p) => _ptz('start', 'GotoPreset', arg2: int.parse(p.id));

  @override
  Future<void> addPreset(String name) async =>
      _ptz('start', 'SetPreset', arg2: _freeId(await presets(), [for (var i = 1; i <= 255; i++) i]));
}

/// Service PTZ ONVIF.
class OnvifPtz extends PtzDriver {
  OnvifPtz(this.client, this.service, this.profile, {required super.panTilt, required super.zoom});

  final OnvifClient client;
  final Uri service;
  final String profile;

  /// `null` sans service PTZ ou sans profil vidéo qui l'utilise.
  static Future<OnvifPtz?> detect(OnvifClient client) async {
    final caps = await client.call('<tds:GetCapabilities><tds:Category>All</tds:Category></tds:GetCapabilities>');
    Uri? service(String name) => Uri.tryParse(textAt(caps, 'Capabilities/$name/XAddr') ?? '');
    final ptz = service('PTZ');
    final media = service('Media');
    if (ptz == null || ptz.path.isEmpty || media == null || media.path.isEmpty) return null;
    final r = await client.call('<GetProfiles xmlns="http://www.onvif.org/ver10/media/wsdl"/>', service: media);
    for (final p in r.descendantElements.where((e) => e.localName == 'Profiles')) {
      final config = findElement(p, 'PTZConfiguration');
      final token = p.getAttribute('token');
      if (config == null || token == null) continue;
      final panTilt = findElement(config, 'DefaultContinuousPanTiltVelocitySpace') != null;
      final zoom = findElement(config, 'DefaultContinuousZoomVelocitySpace') != null;
      final unknown = !panTilt && !zoom; // Champs facultatifs.
      return OnvifPtz(client, ptz, token, panTilt: panTilt || unknown, zoom: zoom || unknown);
    }
    return null;
  }

  Future<XmlElement> _call(String action, [String body = '']) => client.call(
      '<$action xmlns="http://www.onvif.org/ver20/ptz/wsdl"><ProfileToken>${xmlEscape(profile)}</ProfileToken>'
      '$body</$action>',
      service: service);

  @override
  Future<void> move(PtzMove m) {
    if (m.isStop) return _call('Stop', '<PanTilt>true</PanTilt><Zoom>true</Zoom>');
    String v(double x) => x.toStringAsFixed(2);
    return _call(
        'ContinuousMove',
        '<Velocity>'
            '${m.pan != 0 || m.tilt != 0 ? '<tt:PanTilt x="${v(m.pan)}" y="${v(m.tilt)}"/>' : ''}'
            '${m.zoom != 0 ? '<tt:Zoom x="${v(m.zoom)}"/>' : ''}'
            '</Velocity>');
  }

  @override
  Future<List<PtzPreset>> presets() async {
    final r = await _call('GetPresets');
    return [
      for (final e in r.descendantElements.where((e) => e.localName == 'Preset'))
        if (e.getAttribute('token') case final token?) PtzPreset(token, textAt(e, 'Name') ?? 'Position $token'),
    ];
  }

  @override
  Future<void> gotoPreset(PtzPreset p) => _call('GotoPreset', '<PresetToken>${xmlEscape(p.id)}</PresetToken>');

  @override
  Future<void> addPreset(String name) => _call('SetPreset', '<PresetName>${xmlEscape(name)}</PresetName>');
}

int _freeId(List<PtzPreset> used, List<int> candidates) {
  final ids = {for (final p in used) p.id};
  return candidates.firstWhere((i) => !ids.contains('$i'),
      orElse: () => throw CameraException('Toutes les positions sont déjà utilisées'));
}
