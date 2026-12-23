import 'package:flutter/widgets.dart';

/// Carries the user's "Saydamlığı azalt" setting down the tree.
///
/// Mounted above the navigator, so that dialogs and sheets see it too. Where
/// the value is stored is not decided here.
class AppEffects extends InheritedTheme {
  const AppEffects({
    super.key,
    required this.reduceTransparency,
    required super.child,
  });

  final bool reduceTransparency;

  /// True when glass must be drawn opaque: the user reduced transparency or the
  /// system asks to remove animations (MASTER §6).
  static bool reducedOf(BuildContext context) {
    final effects = context.dependOnInheritedWidgetOfExactType<AppEffects>();
    return (effects?.reduceTransparency ?? false) ||
        MediaQuery.disableAnimationsOf(context);
  }

  @override
  Widget wrap(BuildContext context, Widget child) =>
      AppEffects(reduceTransparency: reduceTransparency, child: child);

  @override
  bool updateShouldNotify(AppEffects oldWidget) =>
      reduceTransparency != oldWidget.reduceTransparency;
}
