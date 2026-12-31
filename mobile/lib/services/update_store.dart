import 'package:flutter/services.dart' show PlatformException;
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps on this phone when the app looked for a new version, and what it found.
///
/// Open it before the first frame: afterwards everything can be read at once.
class UpdateStore {
  const UpdateStore(this._preferences);

  static Future<UpdateStore> open() async {
    try {
      return UpdateStore(await SharedPreferences.getInstance());
    } on PlatformException {
      // The app must open without it too.
      return const UpdateStore(null);
    }
  }

  static const checkedKey = 'update.checked';
  static const latestKey = 'update.latest';

  final SharedPreferences? _preferences;

  // `getInt` and `getString` throw when the stored value has another type.
  DateTime? get checked => switch (_preferences?.get(checkedKey)) {
    final int time => DateTime.fromMillisecondsSinceEpoch(time),
    _ => null,
  };

  String? get latest => switch (_preferences?.get(latestKey)) {
    final String version => version,
    _ => null,
  };

  Future<void> setChecked(DateTime time) => _write(
    (preferences) =>
        preferences.setInt(checkedKey, time.millisecondsSinceEpoch),
  );

  Future<void> setLatest(String? version) => _write(
    (preferences) => version == null
        ? preferences.remove(latestKey)
        : preferences.setString(latestKey, version),
  );

  Future<void> _write(Future<bool> Function(SharedPreferences) write) async {
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await write(preferences);
    } on PlatformException {
      // The next start looks again.
    }
  }
}
