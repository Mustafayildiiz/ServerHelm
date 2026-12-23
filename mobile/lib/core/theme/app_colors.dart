import 'package:flutter/material.dart';

/// Colour tokens of the design system (MASTER §2 and §6).
///
/// This is the only place that contains raw colour values. Screens and widgets
/// read them through `context.colors`.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.separator,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.accentSubtle,
    required this.success,
    required this.warning,
    required this.error,
    required this.neutral,
    required this.successBg,
    required this.warningBg,
    required this.errorBg,
    required this.neutralBg,
    required this.scrim,
    required this.chartGrid,
    required this.controlThumb,
    required this.dialogButton,
    required this.glassBar,
    required this.glassSheet,
    required this.glassDialog,
    required this.glassBarShadow,
    required this.glassSheetShadow,
    required this.glassDialogShadow,
    required this.glassEdge,
    required this.glassHighlight,
    required this.glassHairline,
    required this.glassActive,
    required this.glassActiveEdge,
    required this.opaqueBar,
    required this.opaqueSheet,
    required this.opaqueDialog,
  });

  /// `bg/canvas`: screen background.
  final Color canvas;

  /// `bg/surface`: card, list, chart, form.
  final Color surface;

  /// `bg/raised`: nested surface, pressed row, input fill.
  final Color raised;

  /// `border/separator`: row separator only, cards have no border.
  final Color separator;

  final Color textPrimary;
  final Color textSecondary;

  /// `text/tertiary`: timestamps and hints. Never used on glass.
  final Color textTertiary;

  /// `accent/default`: the single accent colour.
  final Color accent;

  /// `accent/on`: text on an accent or danger fill.
  final Color onAccent;
  final Color accentSubtle;

  final Color success;
  final Color warning;
  final Color error;
  final Color neutral;
  final Color successBg;
  final Color warningBg;
  final Color errorBg;
  final Color neutralBg;

  /// `overlay/scrim`: behind sheets and dialogs.
  final Color scrim;
  final Color chartGrid;
  final Color controlThumb;

  /// Secondary button fill inside a dialog. It has to differ from the dialog
  /// fill: that is `bg/surface` in dark mode and `bg/raised` in light mode,
  /// where the dialog itself is as white as `bg/surface`.
  final Color dialogButton;

  final Color glassBar;
  final Color glassSheet;
  final Color glassDialog;
  final Color glassBarShadow;
  final Color glassSheetShadow;
  final Color glassDialogShadow;
  final Color glassEdge;
  final Color glassHighlight;
  final Color glassHairline;
  final Color glassActive;
  final Color glassActiveEdge;

  /// Fills of the reduced-effect variant (no blur).
  final Color opaqueBar;
  final Color opaqueSheet;
  final Color opaqueDialog;

  static const dark = AppColors(
    canvas: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    raised: Color(0xFF2C2C2E),
    separator: Color(0xFF38383A),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFAEAEB2),
    textTertiary: Color(0xFF98989D),
    accent: Color(0xFF409CFF),
    onAccent: Color(0xFF000000),
    accentSubtle: Color(0x1F409CFF), // 12%
    success: Color(0xFF30D158),
    warning: Color(0xFFFF9F0A),
    error: Color(0xFFFF6961),
    neutral: Color(0xFF98989D),
    successBg: Color(0x2930D158), // 16%
    warningBg: Color(0x29FF9F0A),
    errorBg: Color(0x29FF6961),
    neutralBg: Color(0x2998989D),
    scrim: Color(0x99000000), // 60%
    chartGrid: Color(0x14FFFFFF), // 8%
    controlThumb: Color(0xFF636366),
    dialogButton: Color(0xFF1C1C1E),
    glassBar: Color(0xA82C2C2E), // 66%
    glassSheet: Color(0xCC1C1C1E), // 80%
    glassDialog: Color(0xE02C2C2E), // 88%
    glassBarShadow: Color(0x80000000), // 50%
    glassSheetShadow: Color(0x66000000), // 40%
    glassDialogShadow: Color(0x73000000), // 45%
    glassEdge: Color(0x4DFFFFFF), // 30%
    glassHighlight: Color(0x73FFFFFF), // 45%
    glassHairline: Color(0x00000000), // none
    glassActive: Color(0x29FFFFFF), // 16%
    glassActiveEdge: Color(0x38FFFFFF), // 22%
    opaqueBar: Color(0xFF1C1C1E),
    opaqueSheet: Color(0xFF1C1C1E),
    opaqueDialog: Color(0xFF2C2C2E),
  );

  static const light = AppColors(
    canvas: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFEBEBF0),
    separator: Color(0xFFD8D8DC),
    textPrimary: Color(0xFF000000),
    textSecondary: Color(0xFF48484A),
    textTertiary: Color(0xFF636366),
    accent: Color(0xFF0B5FD1),
    onAccent: Color(0xFFFFFFFF),
    accentSubtle: Color(0x140B5FD1), // 8%
    success: Color(0xFF1B7A40),
    warning: Color(0xFF8A5400),
    error: Color(0xFFC42B2B),
    neutral: Color(0xFF636366),
    successBg: Color(0x1F1B7A40), // 12%
    warningBg: Color(0x1F8A5400),
    errorBg: Color(0x1FC42B2B),
    neutralBg: Color(0x1F636366),
    scrim: Color(0x59000000), // 35%
    chartGrid: Color(0x14000000), // 8%
    controlThumb: Color(0xFFFFFFFF),
    dialogButton: Color(0xFFEBEBF0),
    glassBar: Color(0xC2FFFFFF), // 76%
    glassSheet: Color(0xD9FFFFFF), // 85%
    glassDialog: Color(0xE6FFFFFF), // 90%
    glassBarShadow: Color(0x24000000), // 14%
    glassSheetShadow: Color(0x1F000000), // 12%
    glassDialogShadow: Color(0x29000000), // 16%
    glassEdge: Color(0xE6FFFFFF), // 90%
    glassHighlight: Color(0xFFFFFFFF), // 100%
    glassHairline: Color(0x0F000000), // 6%
    glassActive: Color(0x12000000), // 7%
    glassActiveEdge: Color(0x0F000000), // 6%
    opaqueBar: Color(0xFFFFFFFF),
    opaqueSheet: Color(0xFFFFFFFF),
    opaqueDialog: Color(0xFFFFFFFF),
  );

  /// Tokens are a fixed set per brightness; there is nothing to override.
  @override
  AppColors copyWith() => this;

  /// Dark and light switch at the midpoint; no in-between palette exists.
  @override
  AppColors lerp(AppColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
