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

  void setTheme(ThemeMode theme) => _set((
    theme: theme,
    accent: state.accent,
    glass: state.glass,
    motion: state.motion,
  ));

  void setAccent(AppAccent accent) => _set((
    theme: state.theme,
    accent: accent,
    glass: state.glass,
    motion: state.motion,
  ));

  void setGlass(bool glass) => _set((
    theme: state.theme,
    accent: state.accent,
    glass: glass,
    motion: state.motion,
  ));

  void setMotion(bool motion) => _set((
    theme: state.theme,
    accent: state.accent,
    glass: state.glass,
    motion: motion,
  ));

  void _set(Appearance value) {
    state = value;
    unawaited(ref.read(appearanceStoreProvider).write(value));
  }
}
