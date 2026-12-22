import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'models.dart';

/// Mot de passe maître refusé.
class WrongMasterPassword implements Exception {
  const WrongMasterPassword();
  @override
  String toString() => 'Mot de passe maître incorrect';
}

/// En-tête du coffre, enregistré dans le fichier des projets.
///
/// Les mots de passe sont chiffrés avec une clé aléatoire, elle-même chiffrée
/// ([wrappedKey]) par une clé dérivée du mot de passe maître (Argon2id). Changer
/// le mot de passe maître ne rechiffre donc que cette clé.
class VaultHeader {
  const VaultHeader({
    required this.salt,
    required this.memory,
    required this.iterations,
    required this.parallelism,
    required this.wrappedKey,
  });

  final String salt;

  /// Mémoire Argon2id, en Kio.
  final int memory;
  final int iterations;
  final int parallelism;
  final Secret wrappedKey;

  Map<String, Object?> toJson() => {
    'kdf': 'argon2id',
    'salt': salt,
    'memory': memory,
    'iterations': iterations,
    'parallelism': parallelism,
    'wrappedKey': wrappedKey.toJson(),
  };

  static VaultHeader? fromJson(Object? j) {
    if (j == null) return null;
    if (j is! Map || j['kdf'] != 'argon2id') throw const FormatException('Coffre de mots de passe non reconnu');
    return VaultHeader(
      salt: j['salt'] as String,
      memory: j['memory'] as int,
      iterations: j['iterations'] as int,
      parallelism: j['parallelism'] as int,
      wrappedKey: Secret.fromJson(j['wrappedKey'])!,
    );
  }
}

/// Coffre déverrouillé : chiffre et déchiffre les mots de passe.
class Vault {
  Vault._(this.header, this._key);

  final VaultHeader header;
  final List<int> _key;

  static const minMasterLength = 8;

  // 64 Mio et 3 passes (RFC 9106) : environ une seconde par essai.
  static const _memory = 64 * 1024;
  static const _iterations = 3;
  static const _parallelism = 1;
  static const _wrapContext = 'dashtools-vault-key';

  static final _aes = DartAesGcm.with256bits();

  static Future<Vault> create(String master) => _wrap(master, _randomBytes(32));

  /// Lève [WrongMasterPassword] si [master] n'est pas le bon.
  static Future<Vault> unlock(VaultHeader header, String master) async {
    final kek = await _derive(master, header);
    try {
      return Vault._(header, await _open(header.wrappedKey, kek, _wrapContext));
    } on SecretBoxAuthenticationError {
      throw const WrongMasterPassword();
    }
  }

  /// Même coffre, protégé par un nouveau mot de passe maître.
  Future<Vault> changeMaster(String master) => _wrap(master, _key);

  /// [context] (l'id de l'appareil) lie le secret à son appareil : recopié sur
  /// un autre dans le fichier, il ne se déchiffre plus.
  Future<Secret> encrypt(String text, String context) => _seal(utf8.encode(text), _key, context);

  Future<String> decrypt(Secret secret, String context) async => utf8.decode(await _open(secret, _key, context));

  static Future<Vault> _wrap(String master, List<int> key) async {
    var header = VaultHeader(
      salt: base64Encode(_randomBytes(16)),
      memory: _memory,
      iterations: _iterations,
      parallelism: _parallelism,
      wrappedKey: const Secret(nonce: '', data: ''),
    );
    final kek = await _derive(master, header);
    header = VaultHeader(
      salt: header.salt,
      memory: header.memory,
      iterations: header.iterations,
      parallelism: header.parallelism,
      wrappedKey: await _seal(key, kek, _wrapContext),
    );
    return Vault._(header, key);
  }

  /// Volontairement lent : exécuté hors du fil de l'interface.
  static Future<List<int>> _derive(String master, VaultHeader h) {
    final salt = base64Decode(h.salt);
    final (memory, iterations, parallelism) = (h.memory, h.iterations, h.parallelism);
    return Isolate.run(() async {
      final kdf = DartArgon2id(memory: memory, iterations: iterations, parallelism: parallelism, hashLength: 32);
      final key = await kdf.deriveKey(secretKey: SecretKey(utf8.encode(master)), nonce: salt);
      return key.extractBytes();
    });
  }

  static Future<Secret> _seal(List<int> clear, List<int> key, String context) async {
    final box = await _aes.encrypt(
      clear,
      secretKey: SecretKey(key),
      nonce: _randomBytes(12),
      aad: utf8.encode(context),
    );
    return Secret(nonce: base64Encode(box.nonce), data: base64Encode([...box.cipherText, ...box.mac.bytes]));
  }

  static Future<List<int>> _open(Secret s, List<int> key, String context) {
    final bytes = base64Decode(s.data);
    final cut = bytes.length - 16;
    return _aes.decrypt(
      SecretBox(bytes.sublist(0, cut), nonce: base64Decode(s.nonce), mac: Mac(bytes.sublist(cut))),
      secretKey: SecretKey(key),
      aad: utf8.encode(context),
    );
  }

  static List<int> _randomBytes(int n) {
    final r = Random.secure();
    return [for (var i = 0; i < n; i++) r.nextInt(256)];
  }
}
