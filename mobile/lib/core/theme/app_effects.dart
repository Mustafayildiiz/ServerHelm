import 'package:flutter/widgets.dart';

/// Carries the user's "Cam efekti" setting down the tree.
///
/// Mounted above the navigator, so that every route sees it. The "Animasyonlar"
/// setting does not need its own carrier: `AppFrame` merges it into
/// [MediaQueryData.disableAnimations], which `AppMotion` reads. The two settings do
/// not affect each other.
class AppEffects extends InheritedTheme {
  const AppEffects({super.key, required this.glass, required super.child});

  final bool glass;

  /// False when the menu must be drawn opaque.
  static bool glassOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppEffects>()?.glass ?? true;

  @override
  Widget wrap(BuildContext context, Widget child) =>
      AppEffects(glass: glass, child: child);

  @override
  bool updateShouldNotify(AppEffects oldWidget) => glass != oldWidget.glass;
}
