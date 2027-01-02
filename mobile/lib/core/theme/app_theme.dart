import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_text.dart';

/// Material themes built from the tokens. Material widgets that the app uses
/// directly (text field, switch, spinner, date picker) follow them as well.
abstract final class AppTheme {
  static ThemeData get dark => of(Brightness.dark, AppAccent.graphite);
  static ThemeData get light => of(Brightness.light, AppAccent.graphite);

  /// The theme with the main colour of the user. Built once per combination.
  static ThemeData of(
    Brightness brightness,
    AppAccent accent, [
    DarkBase darkBase = DarkBase.black,
  ]) {
    final colors = AppColors.of(brightness, accent, darkBase);
    return _built[colors] ??= _build(brightness, colors);
  }

  // The palettes are compared as objects: there is one for each combination.
  static final Map<AppColors, ThemeData> _built = {};

  /// [theme] with pages that change at once.
  static ThemeData withoutPageTransitions(ThemeData theme) =>
      theme.copyWith(pageTransitionsTheme: _noTransitions);

  static const _noTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: _NoTransitionsBuilder(),
      TargetPlatform.iOS: _NoTransitionsBuilder(),
    },
  );

  /// Transparent system bars with icons that contrast with the canvas.
  static SystemUiOverlayStyle overlayStyle(Brightness brightness) {
    final icons = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: brightness,
      statusBarIconBrightness: icons,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ThemeData _build(Brightness brightness, AppColors colors) {
    final base = ThemeData(brightness: brightness);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.accent,
          brightness: brightness,
        ).copyWith(
          primary: colors.accent,
          onPrimary: colors.onAccent,
          secondary: colors.accent,
          onSecondary: colors.onAccent,
          error: colors.error,
          onError: colors.onAccent,
          surface: colors.surface,
          onSurface: colors.textPrimary,
          onSurfaceVariant: colors.textSecondary,
          surfaceContainerLowest: colors.canvas,
          surfaceContainerLow: colors.surface,
          surfaceContainer: colors.surface,
          surfaceContainerHigh: colors.surface,
          surfaceContainerHighest: colors.raised,
          outline: colors.textTertiary,
          outlineVariant: colors.separator,
          surfaceTint: Colors.transparent,
        );

    return base.copyWith(
      // The background of the license page.
      cardColor: colors.canvas,
      colorScheme: scheme,
      extensions: [colors],
      scaffoldBackgroundColor: colors.canvas,
      canvasColor: colors.canvas,
      dividerColor: colors.separator,
      splashFactory: NoSplash.splashFactory,
      highlightColor: colors.accentSubtle,
      hoverColor: colors.accentSubtle,
      focusColor: colors.accentSubtle,
      textTheme: _textTheme(base.textTheme, colors.textPrimary),
      iconTheme: IconThemeData(
        size: AppSizes.icon,
        color: colors.textPrimary,
        applyTextScaling: false,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.accent),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.accent,
        selectionHandleColor: colors.accent,
        selectionColor: colors.accent.withValues(alpha: _selectionOpacity),
      ),
      // Links such as "Parolamı unuttum".
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          disabledForegroundColor: colors.textTertiary,
          textStyle: AppText.button,
          minimumSize: const Size.square(AppSizes.touch),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.full),
        ),
      ),
    );
  }

  static const double _selectionOpacity = 0.3;

  static TextTheme _textTheme(TextTheme base, Color color) {
    TextStyle style(TextStyle token) => token.copyWith(color: color);
    return base.copyWith(
      displayLarge: style(AppText.largeTitle),
      displayMedium: style(AppText.largeTitle),
      displaySmall: style(AppText.largeTitle),
      headlineLarge: style(AppText.largeTitle),
      headlineMedium: style(AppText.title),
      headlineSmall: style(AppText.title),
      titleLarge: style(AppText.title),
      titleMedium: style(AppText.headline),
      titleSmall: style(AppText.footnoteStrong),
      bodyLarge: style(AppText.body),
      bodyMedium: style(AppText.body),
      bodySmall: style(AppText.footnote),
      labelLarge: style(AppText.button),
      labelMedium: style(AppText.footnoteStrong),
      labelSmall: style(AppText.caption),
    );
  }
}

class _NoTransitionsBuilder extends PageTransitionsBuilder {
  const _NoTransitionsBuilder();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
