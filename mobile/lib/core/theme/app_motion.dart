import 'package:flutter/widgets.dart';

/// Motion tokens (MASTER §7).
///
/// Everything here becomes instant when animations are off, either by the
/// "Animasyonlar" setting or by the system. `AppFrame` merges both into
/// [MediaQueryData.disableAnimations].
abstract final class AppMotion {
  /// Fast start and a long soft landing: menu and sheet.
  static const emphasized = Cubic(0.32, 0.72, 0, 1);

  // The menu. The lens stretches because its edges take different times.
  static const lensLead = Duration(milliseconds: 240);
  static const lensTrail = Duration(milliseconds: 500);
  static const tabResize = Duration(milliseconds: 420);
  static const tabName = Duration(milliseconds: 200);

  // The sheet only slides.
  static const sheetEnter = Duration(milliseconds: 340);
  static const sheetExit = Duration(milliseconds: 220);

  // Dialog, context menu and snackbar.
  static const enterDuration = Duration(milliseconds: 200);
  static const exitDuration = Duration(milliseconds: 150);
  static const curve = Curves.easeOut;

  /// Start scale of a floating layer that fades in.
  static const double enterScale = 0.96;

  /// Size of a custom control while it is pressed. Fading it would need an extra
  /// drawing pass.
  static const double pressedScale = 0.92;

  /// How long a snackbar stays visible.
  static const snackbar = Duration(seconds: 4);

  static bool enabledOf(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context);

  /// [duration], or zero when animations are off.
  static Duration of(BuildContext context, Duration duration) =>
      enabledOf(context) ? duration : Duration.zero;
}
