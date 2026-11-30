/// Version sémantique `X.Y.Z` (préfixe `v`, suffixe `+build` et `-pre` tolérés).
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, {this.preRelease = ''});

  final int major;
  final int minor;
  final int patch;

  /// Vide pour une version finale (`1.2.0-beta.1` -> `beta.1`).
  final String preRelease;

  static final _re = RegExp(r'^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?(?:\+.*)?$');

  /// `null` si [text] n'est pas une version.
  static AppVersion? tryParse(String text) {
    final m = _re.firstMatch(text.trim());
    if (m == null) return null;
    return AppVersion(int.parse(m[1]!), int.parse(m[2] ?? '0'), int.parse(m[3] ?? '0'), preRelease: m[4] ?? '');
  }

  bool get isPreRelease => preRelease.isNotEmpty;

  @override
  int compareTo(AppVersion other) {
    for (final d in [major - other.major, minor - other.minor, patch - other.patch]) {
      if (d != 0) return d.sign;
    }
    // Une version finale passe devant ses pré-versions.
    if (preRelease == other.preRelease) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;
    return preRelease.compareTo(other.preRelease).sign;
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;

  @override
  bool operator ==(Object other) => other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() => '$major.$minor.$patch${isPreRelease ? '-$preRelease' : ''}';
}
