/// The three numbers of a version of the app. The build number does not count (K-87).
///
/// Without Flutter: `tool/release.dart` uses it too.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch);

  /// Reads "1.10.0", `null` for anything else.
  static AppVersion? parse(String text) => _read(_version.firstMatch(text));

  /// Reads the version in the title of a release, see [releaseTitle]. Older releases have
  /// only a build number there.
  static AppVersion? ofRelease(String title) =>
      _read(_release.firstMatch(title));

  static final _version = RegExp(r'^(\d{1,6})\.(\d{1,6})\.(\d{1,6})$');
  static final _release = RegExp(
    r'^ServerHelm (\d{1,6})\.(\d{1,6})\.(\d{1,6}) \(\d{1,9}\)$',
  );

  static AppVersion? _read(RegExpMatch? match) => match == null
      ? null
      : AppVersion(
          int.parse(match[1]!),
          int.parse(match[2]!),
          int.parse(match[3]!),
        );

  final int major;
  final int minor;
  final int patch;

  /// The title of the GitHub release (docs/12, Yeni sürüm bildirimi).
  String releaseTitle(int build) => 'ServerHelm $this ($build)';

  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
