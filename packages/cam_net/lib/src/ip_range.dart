import 'dart:io';

/// Une plage d'adresses IPv4 à scanner.
///
/// Formats acceptés (séparés par virgules, espaces ou retours à la ligne) :
/// * `192.168.1.0/24` (CIDR) ;
/// * `192.168.1.10-192.168.1.50` ou `192.168.1.10-50` ;
/// * `192.168.1.64` (adresse seule).
class IpRange {
  IpRange(this.start, this.end) {
    if (end < start) throw FormatException('Plage inversée : ${intToIp(start)}-${intToIp(end)}');
  }

  /// Première et dernière adresse (incluses), sous forme d'entiers 32 bits.
  final int start;
  final int end;

  /// Taille maximale acceptée pour un scan (un /16).
  static const maxAddresses = 65536;

  int get length => end - start + 1;

  Iterable<String> get addresses sync* {
    for (var i = start; i <= end; i++) {
      yield intToIp(i);
    }
  }

  bool contains(String ip) {
    final v = ipToInt(ip);
    return v >= start && v <= end;
  }

  @override
  String toString() => start == end ? intToIp(start) : '${intToIp(start)}-${intToIp(end)}';

  /// Analyse une seule expression de plage.
  static IpRange parse(String input) {
    final s = input.trim();
    if (s.contains('/')) {
      final [ip, p] = s.split('/');
      final prefix = int.tryParse(p);
      if (prefix == null || prefix < 0 || prefix > 32) {
        throw FormatException('Préfixe CIDR invalide : $s');
      }
      final base = ipToInt(ip);
      final mask = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
      final network = base & mask;
      final broadcast = network | (~mask & 0xFFFFFFFF);
      // On exclut adresse réseau et broadcast pour les préfixes < /31.
      if (prefix < 31) return IpRange(network + 1, broadcast - 1);
      return IpRange(network, broadcast);
    }
    if (s.contains('-')) {
      final [a, b] = s.split('-').map((e) => e.trim()).toList();
      final start = ipToInt(a);
      final int end;
      if (b.contains('.')) {
        end = ipToInt(b);
      } else {
        final last = int.tryParse(b);
        if (last == null || last < 0 || last > 255) {
          throw FormatException('Fin de plage invalide : $s');
        }
        end = (start & 0xFFFFFF00) | last;
      }
      return IpRange(start, end);
    }
    final v = ipToInt(s);
    return IpRange(v, v);
  }

  /// Analyse une liste d'expressions et vérifie la taille totale.
  static List<IpRange> parseList(String input, {int maxTotal = maxAddresses}) {
    final parts = input
        .split(RegExp(r'[,;\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) throw const FormatException('Aucune plage saisie');
    final ranges = parts.map(parse).toList();
    final total = ranges.fold<int>(0, (n, r) => n + r.length);
    if (total > maxTotal) {
      throw FormatException('Plage trop grande ($total adresses, maximum $maxTotal)');
    }
    return ranges;
  }

  /// Plage /24 de chaque interface IPv4 locale (hors loopback), utile comme valeur par défaut.
  static Future<List<IpRange>> localSubnets() async {
    final result = <IpRange>[];
    for (final iface in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final addr in iface.addresses) {
        if (addr.isLoopback || addr.isLinkLocal) continue;
        result.add(parse('${addr.address}/24'));
      }
    }
    return result;
  }
}

int ipToInt(String ip) {
  final parts = ip.trim().split('.');
  if (parts.length != 4) throw FormatException('Adresse IPv4 invalide : $ip');
  var v = 0;
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0 || n > 255) throw FormatException('Adresse IPv4 invalide : $ip');
    v = (v << 8) | n;
  }
  return v;
}

String intToIp(int v) => [24, 16, 8, 0].map((s) => (v >> s) & 0xFF).join('.');

bool isValidIpv4(String ip) {
  try {
    ipToInt(ip);
    return true;
  } on FormatException {
    return false;
  }
}
