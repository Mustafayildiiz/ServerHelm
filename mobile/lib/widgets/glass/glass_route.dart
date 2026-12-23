import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';

/// Opens a floating glass layer (dialog, sheet or menu) above everything else.
///
/// The layer fades and scales in from [origin]; it never slides, and the blur
/// itself is not animated (MASTER §7). Tapping outside or going back closes it
/// through `Navigator.maybePop`, so a [PopScope] inside can object.
Future<T?> showGlassLayer<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment origin = Alignment.center,
  bool scrim = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push(
    _GlassRoute<T>(
      enter: AppMotion.enter(context),
      exit: AppMotion.exit(context),
      barrierColor: scrim ? context.colors.scrim : Colors.transparent,
      barrierLabel: Strings.closeSheet,
      pageBuilder: (context, _, _) => themes.wrap(Builder(builder: builder)),
      transitionBuilder: (context, animation, _, child) {
        final curved = animation.drive(CurveTween(curve: AppMotion.curve));
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            alignment: origin,
            scale: Tween<double>(
              begin: AppMotion.enterScale,
              end: 1,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _GlassRoute<T> extends RawDialogRoute<T> {
  _GlassRoute({
    required super.pageBuilder,
    required super.barrierColor,
    required super.barrierLabel,
    required super.transitionBuilder,
    required Duration enter,
    required this.exit,
  }) : super(transitionDuration: enter);

  final Duration exit;

  @override
  Duration get reverseTransitionDuration => exit;
}
