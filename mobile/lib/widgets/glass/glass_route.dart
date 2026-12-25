import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import 'layer_scope.dart';

/// Opens a dialog or a menu above everything else.
///
/// The layer fades in and grows a little from [origin] (MASTER §7). Tapping outside or
/// going back closes it through `Navigator.maybePop`, so a [PopScope] inside can object.
Future<T?> showGlassLayer<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment origin = Alignment.center,
  bool scrim = true,
}) => _push(
  context,
  _GlassRoute<T>(
    enter: AppMotion.of(context, AppMotion.enterDuration),
    exit: AppMotion.of(context, AppMotion.exitDuration),
    barrierColor: scrim ? context.colors.scrim : Colors.transparent,
    barrierLabel: Strings.closeSheet,
    pageBuilder: _page(context, builder),
    transitionBuilder: (context, animation, _, child) {
      final curved = animation.drive(CurveTween(curve: AppMotion.curve));
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          alignment: origin,
          scale: curved.drive(Tween(begin: AppMotion.enterScale, end: 1)),
          child: child,
        ),
      );
    },
  ),
);

/// Opens a layer that slides in from the bottom edge. [builder] runs once and wraps the
/// moving part in [SheetSlide].
Future<T?> showSlidingLayer<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => _push(
  context,
  _GlassRoute<T>(
    enter: AppMotion.of(context, AppMotion.sheetEnter),
    exit: AppMotion.of(context, AppMotion.sheetExit),
    barrierColor: context.colors.scrim,
    barrierLabel: Strings.closeSheet,
    pageBuilder: _page(context, builder),
    transitionBuilder: (_, _, _, child) => child,
  ),
);

/// Slides [child] by its own height with the transition of the surrounding layer. It is
/// painted once and then only moved.
class SheetSlide extends StatefulWidget {
  const SheetSlide({super.key, required this.child});

  final Widget child;

  @override
  State<SheetSlide> createState() => _SheetSlideState();
}

class _SheetSlideState extends State<SheetSlide> {
  static final _offset = Tween(begin: const Offset(0, 1), end: Offset.zero);

  CurvedAnimation? _curved;
  late Animation<Offset> _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context)!.animation!;
    if (_curved?.parent == route) return;
    _curved?.dispose();
    final curved = CurvedAnimation(
      parent: route,
      curve: AppMotion.emphasized,
      // Closing runs the animation backwards, so an ease-in has to be flipped.
      reverseCurve: Curves.easeIn.flipped,
    );
    _curved = curved;
    _position = curved.drive(_offset);
  }

  @override
  void dispose() {
    _curved?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SlideTransition(
    position: _position,
    child: RepaintBoundary(child: widget.child),
  );
}

RoutePageBuilder _page(BuildContext opener, WidgetBuilder builder) {
  final navigator = Navigator.of(opener, rootNavigator: true);
  final themes = InheritedTheme.capture(from: opener, to: navigator.context);
  return (context, _, _) => themes.wrap(Builder(builder: builder));
}

Future<T?> _push<T>(BuildContext context, _GlassRoute<T> route) {
  LayerScope.add(context, route);
  return Navigator.of(context, rootNavigator: true).push(route);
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
