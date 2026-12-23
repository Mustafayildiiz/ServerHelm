import 'package:flutter/widgets.dart';

/// Motion tokens (MASTER §7): 150-250 ms, ease-out, exit shorter than entry.
abstract final class AppMotion {
  static const enterDuration = Duration(milliseconds: 200);
  static const exitDuration = Duration(milliseconds: 150);
  static const curve = Curves.easeOut;

  /// Start scale of a floating layer that fades in.
  static const double enterScale = 0.96;

  /// Opacity of a custom control while it is pressed.
  static const double pressedOpacity = 0.6;

  /// How long a snackbar stays visible.
  static const snackbar = Duration(seconds: 4);

  /// [enterDuration], or zero when the system asks to remove animations.
  static Duration enter(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : enterDuration;

  /// [exitDuration], or zero when the system asks to remove animations.
  static Duration exit(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : exitDuration;
}
