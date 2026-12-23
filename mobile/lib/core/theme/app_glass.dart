import 'package:flutter/widgets.dart';

import 'app_colors.dart';

/// The three glass recipes (MASTER §6).
enum GlassKind { bar, sheet, dialog }

/// Resolved recipe for one [GlassKind].
@immutable
class GlassStyle {
  const GlassStyle({
    required this.blur,
    required this.fill,
    required this.opaqueFill,
    required this.shadowColor,
    required this.shadowOffset,
    required this.shadowBlur,
  });

  factory GlassStyle.of(GlassKind kind, AppColors colors) => switch (kind) {
    GlassKind.bar => GlassStyle(
      blur: 30,
      fill: colors.glassBar,
      opaqueFill: colors.opaqueBar,
      shadowColor: colors.glassBarShadow,
      shadowOffset: const Offset(0, 8),
      shadowBlur: 24,
    ),
    GlassKind.sheet => GlassStyle(
      blur: 36,
      fill: colors.glassSheet,
      opaqueFill: colors.opaqueSheet,
      shadowColor: colors.glassSheetShadow,
      shadowOffset: const Offset(0, -8),
      shadowBlur: 32,
    ),
    GlassKind.dialog => GlassStyle(
      blur: 40,
      fill: colors.glassDialog,
      opaqueFill: colors.opaqueDialog,
      shadowColor: colors.glassDialogShadow,
      shadowOffset: const Offset(0, 16),
      shadowBlur: 40,
    ),
  };

  /// Blur radius as written in the design file.
  final double blur;
  final Color fill;
  final Color opaqueFill;
  final Color shadowColor;
  final Offset shadowOffset;
  final double shadowBlur;

  /// The design file gives radii, Flutter wants sigmas: half the radius.
  double get blurSigma => blur / 2;
  double get shadowSigma => shadowBlur / 2;

  /// Offset and blur of the inner highlight along the top edge.
  static const highlightOffset = Offset(0, 1);
  static const double highlightSigma = 0.5;
}
