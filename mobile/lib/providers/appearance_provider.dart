import 'dart:async';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../services/appearance_store.dart';

/// `createAppContainer` supplies it, already open.
final appearanceStoreProvider = Provider<AppearanceStore>(
  (_) => const AppearanceStore(null),
);

/// The user's look of the app. A change applies at once and is stored behind it.
final appearanceProvider = NotifierProvider<AppearanceNotifier, Appearance>(
  AppearanceNotifier.new,
);

class AppearanceNotifier extends Notifier<Appearance> {
  @override
  Appearance build() => ref.watch(appearanceStoreProvider).read();

  void setTheme(ThemeMode theme) => _change(theme: theme);

  void setAccent(AppAccent accent) => _change(accent: accent);

  void setDarkBase(DarkBase darkBase) => _change(darkBase: darkBase);

  void setGlass(bool glass) => _change(glass: glass);

  void setMotion(bool motion) => _change(motion: motion);

  void _change({
    ThemeMode? theme,
    AppAccent? accent,
    DarkBase? darkBase,
    bool? glass,
    bool? motion,
  }) {
    state = (
      theme: theme ?? state.theme,
      accent: accent ?? state.accent,
      darkBase: darkBase ?? state.darkBase,
      glass: glass ?? state.glass,
      motion: motion ?? state.motion,
    );
    unawaited(ref.read(appearanceStoreProvider).write(state));
  }
}
