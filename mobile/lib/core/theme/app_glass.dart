import 'package:flutter/painting.dart';

import 'app_colors.dart';

/// The recipe of the glass menu (MASTER §6). The design file gives blur radii,
/// Flutter wants sigmas: half the radius.
abstract final class AppGlass {
  static const double blurSigma = 15;

  /// Bright line inside the top edge.
  static const highlightOffset = Offset(0, 1);
  static const double highlightSigma = 0.5;

  /// Soft shade inside the bottom edge.
  static const lowlightOffset = Offset(0, -2);
  static const double lowlightSigma = 1.5;
}

/// The one soft shadow each floating layer has (MASTER §6).
abstract final class AppShadows {
  /// Menu, top bar buttons, floating button, snackbar and context menu.
  static BoxShadow bar(AppColors colors) => BoxShadow(
    color: colors.barShadow,
    offset: const Offset(0, 8),
    blurRadius: 24,
  );

  static BoxShadow sheet(AppColors colors) => BoxShadow(
    color: colors.sheetShadow,
    offset: const Offset(0, -8),
    blurRadius: 32,
  );

  static BoxShadow dialog(AppColors colors) => BoxShadow(
    color: colors.dialogShadow,
    offset: const Offset(0, 16),
    blurRadius: 40,
  );
}
