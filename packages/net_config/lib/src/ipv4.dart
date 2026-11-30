/// Outils IPv4 : validation, conversions masque / préfixe.
abstract final class Ipv4 {
  static final _re = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');

  static bool isValid(String s) => tryParse(s) != null;

  /// Adresse en entier 32 bits, ou null si invalide.
  static int? tryParse(String s) {
    final m = _re.firstMatch(s.trim());
    if (m == null) return null;
    var v = 0;
    for (var i = 1; i <= 4; i++) {
      final g = m.group(i)!;
      if (g.length > 1 && g.startsWith('0')) return null; // pas de zéros de tête (ambigu)
      final o = int.parse(g);
      if (o > 255) return null;
      v = (v << 8) | o;
    }
    return v;
  }

  static String format(int v) => [24, 16, 8, 0].map((s) => (v >> s) & 0xFF).join('.');

  static int maskOf(int prefix) => prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;

  static String prefixToMask(int prefix) {
    RangeError.checkValueInInterval(prefix, 0, 32, 'prefix');
    return format(maskOf(prefix));
  }

  /// Préfixe d'un masque, à partir de `255.255.255.0`, `/24` ou `24`.
  /// Null si le masque n'est pas contigu ou invalide.
  static int? maskToPrefix(String mask) {
    final s = mask.trim();
    final p = int.tryParse(s.startsWith('/') ? s.substring(1) : s);
    if (p != null) return p >= 0 && p <= 32 ? p : null;
    final v = tryParse(s);
    if (v == null) return null;
    for (var prefix = 0; prefix <= 32; prefix++) {
      if (maskOf(prefix) == v) return prefix;
    }
    return null;
  }

  static bool sameSubnet(String a, String b, int prefix) {
    final x = tryParse(a), y = tryParse(b);
    if (x == null || y == null) return false;
    final m = maskOf(prefix);
    return x & m == y & m;
  }
}
