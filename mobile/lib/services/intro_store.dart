import 'package:flutter/services.dart' show PlatformException;
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps on this phone whether the introduction (27) was seen.
///
/// Open it before the first frame, which may already be the introduction.
class IntroStore {
  const IntroStore(this._preferences);

  static Future<IntroStore> open() async {
    try {
      return IntroStore(await SharedPreferences.getInstance());
    } on PlatformException {
      // The introduction is shown once more.
      return const IntroStore(null);
    }
  }

  static const seenKey = 'intro.seen';

  final SharedPreferences? _preferences;

  // `getBool` throws when the stored value has another type.
  bool get seen => _preferences?.get(seenKey) == true;

  Future<void> setSeen() async {
    try {
      await _preferences?.setBool(seenKey, true);
    } on PlatformException {
      // As above.
    }
  }
}
