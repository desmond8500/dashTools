import 'app_version.dart';

/// Fichier attaché à une release GitHub.
class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.downloadUrl, required this.size});

  factory ReleaseAsset.fromJson(Map<String, dynamic> json) => ReleaseAsset(
    name: json['name'] as String? ?? '',
    downloadUrl: Uri.parse(json['browser_download_url'] as String? ?? ''),
    size: (json['size'] as num?)?.toInt() ?? 0,
  );

  final String name;
  final Uri downloadUrl;
  final int size;
}

/// Release GitHub publiée (tag `vX.Y.Z`).
class ReleaseInfo {
  const ReleaseInfo({
    required this.tag,
    required this.version,
    required this.name,
    required this.notes,
    required this.pageUrl,
    required this.assets,
    this.publishedAt,
    this.preRelease = false,
    this.draft = false,
  });

  /// `null` si le tag n'est pas une version.
  static ReleaseInfo? fromJson(Map<String, dynamic> json) {
    final tag = json['tag_name'] as String? ?? '';
    final version = AppVersion.tryParse(tag);
    if (version == null) return null;
    return ReleaseInfo(
      tag: tag,
      version: version,
      name: (json['name'] as String?)?.trim().isNotEmpty == true ? json['name'] as String : tag,
      notes: json['body'] as String? ?? '',
      pageUrl: Uri.parse(json['html_url'] as String? ?? ''),
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      preRelease: json['prerelease'] == true,
      draft: json['draft'] == true,
      assets: [
        for (final a in (json['assets'] as List? ?? const []))
          if (a is Map<String, dynamic>) ReleaseAsset.fromJson(a),
      ],
    );
  }

  final String tag;
  final AppVersion version;
  final String name;
  final String notes;
  final Uri pageUrl;
  final DateTime? publishedAt;
  final bool preRelease;
  final bool draft;
  final List<ReleaseAsset> assets;

  /// Paquet Windows x64 (`DashTools-X.Y.Z-windows-x64.zip`).
  ///
  /// Les versions 0.3.x ne cherchent que ce zip : il doit rester dans chaque release.
  ReleaseAsset? get windowsAsset => _windows('.zip');

  /// Exécutable Windows portable, en un seul fichier (`DashTools-X.Y.Z-windows-x64.exe`).
  ReleaseAsset? get windowsPortableAsset => _windows('.exe');

  ReleaseAsset? _windows(String ext) {
    for (final a in assets) {
      final n = a.name.toLowerCase();
      if (n.endsWith(ext) && n.contains('windows')) return a;
    }
    return null;
  }
}
