import 'package:flutter/material.dart';

/// The main colour the user picks (MASTER §2, Ana renk). [graphite] is the default.
///
/// The names are stored on the phone, so an existing one must not change.
enum AppAccent { graphite, blue, teal, purple }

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
    required this.accentBar,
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
    required this.glassBar,
    required this.glassEdge,
    required this.glassHighlight,
    required this.glassLowlight,
    required this.glassHairline,
    required this.glassActive,
    required this.glassActiveEdge,
    required this.opaqueBar,
    required this.opaqueEdge,
    required this.opaqueActive,
    required this.barShadow,
    required this.sheetShadow,
    required this.dialogShadow,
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

  /// `accent/bar`: icon and name of the selected tab only.
  final Color accentBar;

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

  // The glass recipe (MASTER §6). Only the menu is made of glass.
  final Color glassBar;
  final Color glassEdge;

  /// Bright line inside the top edge, and a soft shade inside the bottom edge.
  final Color glassHighlight;
  final Color glassLowlight;

  /// Line around the outside of the edge.
  final Color glassHairline;

  /// The lens behind the selected tab.
  final Color glassActive;
  final Color glassActiveEdge;

  /// The opaque counterpart: the menu without glass, and always the top bar buttons,
  /// the floating button, the snackbar and the context menu.
  final Color opaqueBar;
  final Color opaqueEdge;
  final Color opaqueActive;

  final Color barShadow;
  final Color sheetShadow;
  final Color dialogShadow;

  static const dark = AppColors(
    canvas: Color(0xFF0B0D0F),
    surface: Color(0xFF191D21),
    raised: Color(0xFF272D33),
    separator: Color(0xFF2C3339),
    textPrimary: Color(0xFFEEF1F4),
    textSecondary: Color(0xFFA9B2BB),
    textTertiary: Color(0xFF9BA5AF),
    accent: Color(0xFFD3DAE0),
    onAccent: Color(0xFF0B0D0F),
    accentSubtle: Color(0x1FD3DAE0), // 12%
    accentBar: Color(0xFFEEF1F4),
    success: Color(0xFF4CD07D),
    warning: Color(0xFFFFB340),
    error: Color(0xFFFF7A70),
    neutral: Color(0xFFA9B2BB),
    successBg: Color(0x294CD07D), // 16%
    warningBg: Color(0x29FFB340),
    errorBg: Color(0x29FF7A70),
    neutralBg: Color(0x29A9B2BB),
    scrim: Color(0x99000000), // 60%
    chartGrid: Color(0x14FFFFFF), // 8%
    controlThumb: Color(0xFF191D21),
    glassBar: Color(0x8F30363D), // 56%
    glassEdge: Color(0x33FFFFFF), // 20%
    glassHighlight: Color(0x57FFFFFF), // 34%
    glassLowlight: Color(0x33000000), // 20%
    glassHairline: Color(0x00000000), // none
    glassActive: Color(0x26FFFFFF), // 15%
    glassActiveEdge: Color(0x42FFFFFF), // 26%
    opaqueBar: Color(0xFF20262B),
    opaqueEdge: Color(0xFF2C3339),
    opaqueActive: Color(0xFF353E46),
    barShadow: Color(0x80000000), // 50%
    sheetShadow: Color(0x66000000), // 40%
    dialogShadow: Color(0x73000000), // 45%
  );

  static const light = AppColors(
    canvas: Color(0xFFE6EBEF),
    surface: Color(0xFFF5F8FA),
    raised: Color(0xFFDCE4E9),
    separator: Color(0xFFD2DBE1),
    textPrimary: Color(0xFF14202B),
    textSecondary: Color(0xFF465561),
    textTertiary: Color(0xFF4F5E6A),
    accent: Color(0xFF33424E),
    onAccent: Color(0xFFF5F8FA),
    accentSubtle: Color(0x1433424E), // 8%
    accentBar: Color(0xFF14202B),
    success: Color(0xFF146843),
    warning: Color(0xFF855000),
    error: Color(0xFFB0251D),
    neutral: Color(0xFF465561),
    successBg: Color(0x1F146843), // 12%
    warningBg: Color(0x1F855000),
    errorBg: Color(0x1FB0251D),
    neutralBg: Color(0x1F465561),
    scrim: Color(0x6614202B), // 40%
    chartGrid: Color(0x1A14202B), // 10%
    controlThumb: Color(0xFFF5F8FA),
    glassBar: Color(0x9EF0F5F8), // 62%
    glassEdge: Color(0xF2FAFCFD), // 95%
    glassHighlight: Color(0xFFFAFCFD),
    glassLowlight: Color(0x1414202B), // 8%
    glassHairline: Color(0x1214202B), // 7%
    glassActive: Color(0x1714202B), // 9%
    glassActiveEdge: Color(0x1A14202B), // 10%
    opaqueBar: Color(0xFFF5F8FA),
    opaqueEdge: Color(0xFFD2DBE1),
    opaqueActive: Color(0xFFDCE4E9),
    barShadow: Color(0x3314202B), // 20%
    sheetShadow: Color(0x2414202B), // 14%
    dialogShadow: Color(0x2E14202B), // 18%
  );

  /// Accent and bar colour of each main colour: dark, then light.
  static const _accents = {
    AppAccent.blue: (
      dark: (Color(0xFF6EA8FF), Color(0xFFA9CCFF)),
      light: (Color(0xFF1F49C6), Color(0xFF1F49C6)),
    ),
    AppAccent.teal: (
      dark: (Color(0xFF4FC3D0), Color(0xFFA2E4EB)),
      light: (Color(0xFF0A5E6B), Color(0xFF0A5E6B)),
    ),
    AppAccent.purple: (
      dark: (Color(0xFFB7A2FF), Color(0xFFD6CAFF)),
      light: (Color(0xFF5B3BC2), Color(0xFF5B3BC2)),
    ),
  };

  /// The tokens of one theme with the main colour of the user. Always the same
  /// object for the same arguments.
  static AppColors of(Brightness brightness, AppAccent accent) =>
      _all[(brightness, accent)]!;

  static final _all = {
    for (final brightness in Brightness.values)
      for (final accent in AppAccent.values)
        (brightness, accent): _withAccent(brightness, accent),
  };

  static AppColors _withAccent(Brightness brightness, AppAccent name) {
    final isDark = brightness == Brightness.dark;
    final base = isDark ? dark : light;
    final pair = _accents[name];
    if (pair == null) return base;
    final (accent, bar) = isDark ? pair.dark : pair.light;
    return base.copyWith(
      accent: accent,
      accentSubtle: accent.withValues(alpha: base.accentSubtle.a),
      accentBar: bar,
    );
  }

  /// Only the main colour varies; everything else is fixed per brightness.
  @override
  AppColors copyWith({Color? accent, Color? accentSubtle, Color? accentBar}) =>
      AppColors(
        canvas: canvas,
        surface: surface,
        raised: raised,
        separator: separator,
        textPrimary: textPrimary,
        textSecondary: textSecondary,
        textTertiary: textTertiary,
        accent: accent ?? this.accent,
        onAccent: onAccent,
        accentSubtle: accentSubtle ?? this.accentSubtle,
        accentBar: accentBar ?? this.accentBar,
        success: success,
        warning: warning,
        error: error,
        neutral: neutral,
        successBg: successBg,
        warningBg: warningBg,
        errorBg: errorBg,
        neutralBg: neutralBg,
        scrim: scrim,
        chartGrid: chartGrid,
        controlThumb: controlThumb,
        glassBar: glassBar,
        glassEdge: glassEdge,
        glassHighlight: glassHighlight,
        glassLowlight: glassLowlight,
        glassHairline: glassHairline,
        glassActive: glassActive,
        glassActiveEdge: glassActiveEdge,
        opaqueBar: opaqueBar,
        opaqueEdge: opaqueEdge,
        opaqueActive: opaqueActive,
        barShadow: barShadow,
        sheetShadow: sheetShadow,
        dialogShadow: dialogShadow,
      );

  /// The palettes switch at once; no in-between palette exists.
  @override
  AppColors lerp(AppColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// The colours that programs in the terminal use (docs/17, 31). Each is readable on
/// `bg/canvas` of its theme.
enum AnsiColors {
  dark(
    red: Color(0xFFFF7A70),
    green: Color(0xFF4CD07D),
    yellow: Color(0xFFFFB340),
    blue: Color(0xFF6EA8FF),
    magenta: Color(0xFFD59BFF),
    cyan: Color(0xFF4FC3D0),
  ),
  light(
    red: Color(0xFFB0251D),
    green: Color(0xFF146843),
    yellow: Color(0xFF7A4900),
    blue: Color(0xFF1F49C6),
    magenta: Color(0xFF7A2FA8),
    cyan: Color(0xFF0A5E6B),
  );

  const AnsiColors({
    required this.red,
    required this.green,
    required this.yellow,
    required this.blue,
    required this.magenta,
    required this.cyan,
  });

  factory AnsiColors.of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  final Color red;
  final Color green;
  final Color yellow;
  final Color blue;
  final Color magenta;
  final Color cyan;
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
