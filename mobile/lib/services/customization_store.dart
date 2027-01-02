import 'dart:convert';

import 'package:flutter/services.dart' show PlatformException;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/customization.dart';
import '../core/theme/app_colors.dart';

/// Keeps the [Customization] on this phone. It survives signing out, like the appearance.
///
/// Open it before the first frame: afterwards everything can be read at once.
class CustomizationStore {
  const CustomizationStore(this._preferences);

  static Future<CustomizationStore> open() async {
    try {
      return CustomizationStore(await SharedPreferences.getInstance());
    } on PlatformException {
      // The app must open without it too.
      return const CustomizationStore(null);
    }
  }

  static const sectionsKey = 'custom.sections';
  static const hiddenKey = 'custom.hidden';
  static const cardLookKey = 'custom.cardLook';
  static const serverOrderKey = 'custom.serverOrder';
  static const looksKey = 'custom.looks';
  static const pinsKey = 'custom.pins';
  static const terminalSizeKey = 'custom.terminalSize';
  static const terminalColorsKey = 'custom.terminalColors';

  static const _defaults = Customization();

  final SharedPreferences? _preferences;

  /// A missing, unknown or damaged value becomes its default and does not affect the
  /// others.
  Customization read() {
    final sections = _names(sectionsKey, HomeSection.values);
    return Customization(
      // A section that came with a newer version is at the end.
      sections: {...sections, ...HomeSection.values}.toList(),
      hidden: _names(hiddenKey, HomeSection.values),
      cardLook: _name(cardLookKey, CardLook.values, _defaults.cardLook),
      serverOrder: _ids(_json(serverOrderKey)),
      looks: {
        if (_json(looksKey) case final Map<String, Object?> looks)
          for (final MapEntry(key: id, :value) in looks.entries)
            if (value case [final String icon, final String tint])
              if ((
                    _byName(ServerIcon.values, icon),
                    _byName(AppAccent.values, tint),
                  )
                  case (final icon?, final tint?))
                id: (icon: icon, tint: tint),
      },
      pins: {
        if (_json(pinsKey) case final Map<String, Object?> pins)
          for (final MapEntry(key: id, :value) in pins.entries)
            if (_ids(value).take(Customization.mostPins).toList() case final ids
                when ids.isNotEmpty)
              id: ids,
      },
      terminalSize: _name(
        terminalSizeKey,
        TerminalSize.values,
        _defaults.terminalSize,
      ),
      terminalColors: _name(
        terminalColorsKey,
        TerminalColors.values,
        _defaults.terminalColors,
      ),
    );
  }

  Future<void> write(Customization value) async {
    final preferences = _preferences;
    if (preferences == null) return;
    String names(Iterable<Enum> values) =>
        jsonEncode([for (final value in values) value.name]);
    try {
      for (final MapEntry(:key, :value) in {
        sectionsKey: names(value.sections),
        hiddenKey: names(value.hidden),
        cardLookKey: value.cardLook.name,
        serverOrderKey: jsonEncode(value.serverOrder),
        looksKey: jsonEncode({
          for (final MapEntry(key: id, value: look) in value.looks.entries)
            id: [look.icon.name, look.tint.name],
        }),
        pinsKey: jsonEncode(value.pins),
        terminalSizeKey: value.terminalSize.name,
        terminalColorsKey: value.terminalColors.name,
      }.entries) {
        await preferences.setString(key, value);
      }
    } on PlatformException {
      // The choice still applies until the app closes.
    }
  }

  static T? _byName<T extends Enum>(List<T> values, String name) =>
      values.asNameMap()[name];

  // `getString` throws when the stored value has another type.
  T _name<T extends Enum>(String key, List<T> values, T fallback) =>
      switch (_preferences?.get(key)) {
        final String name => _byName(values, name) ?? fallback,
        _ => fallback,
      };

  Set<T> _names<T extends Enum>(String key, List<T> values) => {
    for (final name in _ids(_json(key))) ?_byName(values, name),
  };

  /// The different texts in a list.
  static List<String> _ids(Object? value) => value is List<Object?>
      ? value.whereType<String>().toSet().toList()
      : const [];

  Object? _json(String key) {
    if (_preferences?.get(key) case final String text) {
      try {
        return jsonDecode(text);
      } on FormatException {
        return null;
      }
    }
    return null;
  }
}
