import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart' show PlatformException;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_colors.dart';

/// What the user picked under Ayarlar > Görünüm.
typedef Appearance = ({
  ThemeMode theme,
  AppAccent accent,
  DarkBase darkBase,
  bool glass,
  bool motion,
});

/// Keeps the appearance on this phone. It is not a secret and survives signing out.
///
/// Open it before the first frame: afterwards everything can be read at once.
class AppearanceStore {
  const AppearanceStore(this._preferences);

  static Future<AppearanceStore> open() async {
    try {
      return AppearanceStore(await SharedPreferences.getInstance());
    } on PlatformException {
      // The app must open without its settings too.
      return const AppearanceStore(null);
    }
  }

  static const defaults = (
    theme: ThemeMode.system,
    accent: AppAccent.graphite,
    darkBase: DarkBase.black,
    glass: true,
    motion: true,
  );

  static const themeKey = 'appearance.theme';
  static const accentKey = 'appearance.accent';
  static const darkBaseKey = 'appearance.darkBase';
  static const glassKey = 'appearance.glass';
  static const motionKey = 'appearance.motion';

  final SharedPreferences? _preferences;

  /// A missing, unknown or damaged value becomes its default and does not affect the
  /// others.
  Appearance read() => (
    theme: _enum(themeKey, ThemeMode.values, defaults.theme),
    accent: _enum(accentKey, AppAccent.values, defaults.accent),
    darkBase: _enum(darkBaseKey, DarkBase.values, defaults.darkBase),
    glass: _bool(glassKey, defaults.glass),
    motion: _bool(motionKey, defaults.motion),
  );

  Future<void> write(Appearance value) async {
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await preferences.setString(themeKey, value.theme.name);
      await preferences.setString(accentKey, value.accent.name);
      await preferences.setString(darkBaseKey, value.darkBase.name);
      await preferences.setBool(glassKey, value.glass);
      await preferences.setBool(motionKey, value.motion);
    } on PlatformException {
      // The choice still applies until the app closes.
    }
  }

  // `getString` and `getBool` throw when the stored value has another type.
  T _enum<T extends Enum>(String key, List<T> values, T fallback) =>
      switch (_preferences?.get(key)) {
        final String name => values.asNameMap()[name] ?? fallback,
        _ => fallback,
      };

  bool _bool(String key, bool fallback) => switch (_preferences?.get(key)) {
    final bool value => value,
    _ => fallback,
  };
}
