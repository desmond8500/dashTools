import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'dash_theme.dart';

/// Connexion principale du poste (première carte avec une IPv4).
class LocalConnection {
  const LocalConnection({required this.name, required this.kind, required this.ip});

  final String name;

  /// « Ethernet » ou « Wi-Fi ».
  final String kind;
  final String ip;

  bool get isWifi => kind == 'Wi-Fi';

  static final _virtual = RegExp(
    r'^(lo|docker|veth|br-|virbr|vmnet|vbox|tun|tap|tailscale|zt|utun|awdl|llw|wg)|virtual|vethernet|loopback|hyper-v|vpn',
    caseSensitive: false,
  );
  static final _wifi = RegExp(r'wi-?fi|wlan|^wl|wireless|airport', caseSensitive: false);

  /// Choisit la connexion à afficher parmi les cartes du poste (filaire d'abord).
  static LocalConnection? pick(Iterable<(String name, String ip)> interfaces) {
    final real = [
      for (final (name, ip) in interfaces)
        if (!_virtual.hasMatch(name) && !ip.startsWith('127.') && !ip.startsWith('169.254.'))
          LocalConnection(name: name, kind: _wifi.hasMatch(name) ? 'Wi-Fi' : 'Ethernet', ip: ip),
    ];
    if (real.isEmpty) return null;
    return real.firstWhere((c) => !c.isWifi, orElse: () => real.first);
  }

  static Future<LocalConnection?> detect() async {
    if (kIsWeb) return null;
    try {
      final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
      return pick([
        for (final i in list)
          for (final a in i.addresses) (i.name, a.address),
      ]);
    } on Object {
      return null;
    }
  }
}

/// Bandeau « Ethernet · 192.168.1.20 · Connecté » de l'accueil.
class NetworkStatusBanner extends StatefulWidget {
  const NetworkStatusBanner({super.key, this.onConfigure, this.detect = LocalConnection.detect});

  /// Ouvre le module Réseau ; lien masqué si `null`.
  final VoidCallback? onConfigure;

  /// Injectable pour les tests.
  final Future<LocalConnection?> Function() detect;

  @override
  State<NetworkStatusBanner> createState() => _NetworkStatusBannerState();
}

class _NetworkStatusBannerState extends State<NetworkStatusBanner> {
  LocalConnection? _conn;
  bool _loaded = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final c = await widget.detect();
    if (mounted) {
      setState(() {
        _conn = c;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final c = _conn;
    final connected = c != null;
    final strong = theme.textTheme.titleMedium?.copyWith(fontSize: narrow ? 15 : 17, fontWeight: FontWeight.w600);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 14 : 18, vertical: 12),
      decoration: BoxDecoration(
        color: connected ? DashTheme.greenTint : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(DashTheme.radius),
        border: Border.all(color: connected ? DashTheme.greenTintBorder : theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: connected ? DashTheme.green.withValues(alpha: 0.10) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              c?.isWifi == true ? Icons.wifi : Icons.settings_ethernet,
              color: connected ? DashTheme.green : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Container(
            width: 1,
            height: 32,
            margin: EdgeInsets.symmetric(horizontal: narrow ? 12 : 20),
            color: connected ? DashTheme.greenTintBorder : theme.colorScheme.outlineVariant,
          ),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    !_loaded
                        ? 'Recherche de la connexion...'
                        : c == null
                        ? 'Aucune connexion réseau'
                        : '${c.kind} • ${c.ip}',
                    key: const Key('connection'),
                    style: strong?.copyWith(color: const Color(0xFF0F172A)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: narrow ? 12 : 28),
                if (_loaded) ...[
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: connected ? DashTheme.online : theme.colorScheme.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    connected ? 'Connecté' : 'Déconnecté',
                    style: strong?.copyWith(color: connected ? DashTheme.greenDark : theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
          if (widget.onConfigure != null && !narrow)
            TextButton(
              onPressed: widget.onConfigure,
              style: TextButton.styleFrom(foregroundColor: DashTheme.greenDark, textStyle: strong),
              child: const Text('Configurer', style: TextStyle(decoration: TextDecoration.underline)),
            ),
        ],
      ),
    );
  }
}
