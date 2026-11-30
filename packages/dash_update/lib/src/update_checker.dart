import 'dart:convert';
import 'dart:io';

import 'app_version.dart';
import 'release.dart';

/// Récupère un document JSON (remplaçable dans les tests).
typedef JsonFetcher = Future<Object?> Function(Uri uri);

/// Résultat d'une vérification.
class UpdateCheckResult {
  const UpdateCheckResult({required this.current, this.latest});

  final AppVersion current;

  /// Dernière release publiée (`null` s'il n'y en a aucune).
  final ReleaseInfo? latest;

  bool get updateAvailable => latest != null && latest!.version > current;
}

/// Interroge les GitHub Releases du dépôt de l'application.
class UpdateChecker {
  UpdateChecker({
    this.owner = 'desmond8500',
    this.repo = 'dashtools',
    this.includePreReleases = false,
    JsonFetcher? fetch,
  }) : _fetch = fetch ?? _httpGetJson;

  final String owner;
  final String repo;
  final bool includePreReleases;
  final JsonFetcher _fetch;

  Uri get releasesUri => Uri.https('api.github.com', '/repos/$owner/$repo/releases', {'per_page': '20'});

  Uri get releasesPage => Uri.https('github.com', '/$owner/$repo/releases');

  /// Releases publiées, de la plus récente à la plus ancienne (par version).
  Future<List<ReleaseInfo>> releases() async {
    final data = await _fetch(releasesUri);
    if (data is! List) throw const FormatException('Réponse GitHub inattendue');
    final list =
        [
            for (final r in data)
              if (r is Map<String, dynamic>) ?ReleaseInfo.fromJson(r),
          ].where((r) => !r.draft && (includePreReleases || !r.preRelease)).toList()
          ..sort((a, b) => b.version.compareTo(a.version));
    return list;
  }

  Future<UpdateCheckResult> check(AppVersion current) async {
    final list = await releases();
    return UpdateCheckResult(current: current, latest: list.isEmpty ? null : list.first);
  }

  static Future<Object?> _httpGetJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'DashTools-updater');
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode == 403 || res.statusCode == 429) {
        throw const HttpException('Limite de requêtes GitHub atteinte, réessayez plus tard');
      }
      if (res.statusCode != 200) throw HttpException('GitHub a répondu ${res.statusCode}', uri: uri);
      return jsonDecode(body);
    } finally {
      client.close(force: true);
    }
  }
}
