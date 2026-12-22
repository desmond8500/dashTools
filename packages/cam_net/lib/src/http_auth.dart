import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Réponse HTTP simplifiée.
class CameraResponse {
  CameraResponse(this.statusCode, this.body, this.headers, {List<int>? bytes}) : bytes = bytes ?? utf8.encode(body);
  final int statusCode;
  final String body;

  /// Corps brut (images JPEG des aperçus).
  final List<int> bytes;
  final HttpHeaders headers;
  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// Erreur renvoyée par une caméra (HTTP ou SOAP).
class CameraException implements Exception {
  CameraException(this.message, {this.statusCode, this.body});
  final String message;
  final int? statusCode;
  final String? body;

  bool get isAuthError => statusCode == 401;

  @override
  String toString() => statusCode == null ? message : '$message (HTTP $statusCode)';
}

/// Client HTTP avec authentification Digest (MD5 / SHA-256) et Basic,
/// adapté aux caméras : certificats auto-signés acceptés, délais courts.
class CameraHttpClient {
  CameraHttpClient({
    required this.baseUri,
    this.username,
    this.password,
    this.timeout = const Duration(seconds: 6),
    bool allowSelfSigned = true,
  }) : _client = HttpClient()
          ..connectionTimeout = timeout
          ..badCertificateCallback = ((cert, host, port) => allowSelfSigned);

  final Uri baseUri;
  final String? username;
  final String? password;
  final Duration timeout;
  final HttpClient _client;

  _DigestChallenge? _challenge;
  bool _basic = false;
  int _nc = 0;

  bool get hasCredentials => username != null && password != null;

  void close() => _client.close(force: true);

  Future<CameraResponse> get(String path) => send('GET', path);
  Future<CameraResponse> put(String path, String body, {String contentType = 'application/xml'}) =>
      send('PUT', path, body: body, contentType: contentType);
  Future<CameraResponse> post(String path, String body, {String contentType = 'application/xml'}) =>
      send('POST', path, body: body, contentType: contentType);

  /// Envoie la requête ; sur 401, rejoue avec les identifiants selon le défi reçu.
  Future<CameraResponse> send(String method, String path,
      {String? body, String contentType = 'application/xml'}) async {
    var res = await _raw(method, path, body: body, contentType: contentType, auth: _authHeader(method, path));
    if (res.statusCode == 401 && hasCredentials) {
      final headers = <String>[...?res.headers['www-authenticate']];
      final digest = headers.where((h) => h.toLowerCase().startsWith('digest')).firstOrNull;
      if (digest != null) {
        _challenge = _DigestChallenge.parse(digest);
        _nc = 0;
        _basic = false;
      } else if (headers.any((h) => h.toLowerCase().startsWith('basic'))) {
        _basic = true;
      } else {
        return res;
      }
      res = await _raw(method, path, body: body, contentType: contentType, auth: _authHeader(method, path));
    }
    return res;
  }

  Future<CameraResponse> _raw(String method, String path,
      {String? body, required String contentType, String? auth}) async {
    final uri = baseUri.resolve(path);
    // Sans la requête dans les messages d'erreur : elle peut contenir un mot de passe (CGI Dahua).
    final shown = '${uri.origin}${uri.path}';
    try {
      final req = await _client.openUrl(method, uri).timeout(timeout);
      if (auth != null) req.headers.set(HttpHeaders.authorizationHeader, auth);
      if (body != null) {
        final bytes = utf8.encode(body);
        req.headers.contentType = ContentType.parse('$contentType; charset=utf-8');
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final resp = await req.close().timeout(timeout);
      final bytes = await resp.fold<List<int>>(<int>[], (a, b) => a..addAll(b)).timeout(timeout);
      return CameraResponse(resp.statusCode, utf8.decode(bytes, allowMalformed: true), resp.headers, bytes: bytes);
    } on TimeoutException {
      throw CameraException('Délai dépassé vers $shown');
    } on SocketException catch (e) {
      throw CameraException('Connexion impossible à $shown : ${e.message}');
    } on HandshakeException catch (e) {
      throw CameraException('Erreur TLS avec $shown : ${e.message}');
    } on HttpException catch (e) {
      throw CameraException('Erreur HTTP avec $shown : ${e.message}');
    }
  }

  String? _authHeader(String method, String path) {
    if (!hasCredentials) return null;
    if (_basic) return 'Basic ${base64.encode(utf8.encode('$username:$password'))}';
    final c = _challenge;
    if (c == null) return null;
    _nc++;
    final uriPath = baseUri.resolve(path);
    final digestUri = uriPath.hasQuery ? '${uriPath.path}?${uriPath.query}' : uriPath.path;
    return c.authorization(
      username: username!,
      password: password!,
      method: method,
      uri: digestUri,
      nc: _nc,
      cnonce: _cnonce(),
    );
  }

  static String _cnonce() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}

class _DigestChallenge {
  _DigestChallenge(this.params);
  final Map<String, String> params;

  static _DigestChallenge parse(String header) => _DigestChallenge(parseAuthParams(header));

  String authorization({
    required String username,
    required String password,
    required String method,
    required String uri,
    required int nc,
    required String cnonce,
  }) =>
      digestAuthorization(params,
          username: username, password: password, method: method, uri: uri, nc: nc, cnonce: cnonce);
}

/// Analyse les paramètres `clé="valeur"` d'un en-tête WWW-Authenticate.
Map<String, String> parseAuthParams(String header) {
  final body = header.replaceFirst(RegExp(r'^\s*\w+\s+'), '');
  final out = <String, String>{};
  for (final m in RegExp(r'([\w-]+)\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^,\s]*))').allMatches(body)) {
    out[m.group(1)!.toLowerCase()] = m.group(2) ?? m.group(3) ?? '';
  }
  return out;
}

/// Calcule un en-tête `Authorization: Digest ...` (RFC 7616, qop=auth).
String digestAuthorization(
  Map<String, String> challenge, {
  required String username,
  required String password,
  required String method,
  required String uri,
  required int nc,
  required String cnonce,
}) {
  final realm = challenge['realm'] ?? '';
  final nonce = challenge['nonce'] ?? '';
  final algorithm = (challenge['algorithm'] ?? 'MD5').toUpperCase();
  final hashFn = algorithm.startsWith('SHA-256') ? sha256 : md5;
  String h(String s) => hashFn.convert(utf8.encode(s)).toString();

  var ha1 = h('$username:$realm:$password');
  if (algorithm.endsWith('-SESS')) ha1 = h('$ha1:$nonce:$cnonce');
  final ha2 = h('$method:$uri');
  final qops = (challenge['qop'] ?? '').split(',').map((e) => e.trim()).toList();
  final useQop = qops.contains('auth');
  final ncHex = nc.toRadixString(16).padLeft(8, '0');
  final response = useQop ? h('$ha1:$nonce:$ncHex:$cnonce:auth:$ha2') : h('$ha1:$nonce:$ha2');

  final parts = <String>[
    'username="$username"',
    'realm="$realm"',
    'nonce="$nonce"',
    'uri="$uri"',
    'algorithm=${challenge['algorithm'] ?? 'MD5'}',
    'response="$response"',
    if (useQop) ...['qop=auth', 'nc=$ncHex', 'cnonce="$cnonce"'],
    if (challenge['opaque'] != null) 'opaque="${challenge['opaque']}"',
  ];
  return 'Digest ${parts.join(', ')}';
}
