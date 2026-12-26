import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'glass/layer_scope.dart';

// Every frame of the keyboard animation changes the insets. The widgets here read them,
// so that nothing else has to: what is inside is laid out again, but not built.

/// Keeps [child], the content of a sheet or a dialog, above the keyboard.
class AboveKeyboard extends StatelessWidget {
  const AboveKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: child,
  );
}

/// Keeps [child], the content of a page, above the keyboard. While a sheet or a dialog
/// covers the page, the keyboard belongs to that layer and the page does not move.
class PageAboveKeyboard extends StatefulWidget {
  const PageAboveKeyboard({super.key, required this.child});

  final Widget child;

  @override
  State<PageAboveKeyboard> createState() => _PageAboveKeyboardState();
}

class _PageAboveKeyboardState extends State<PageAboveKeyboard> {
  double _keyboard = 0;

  @override
  Widget build(BuildContext context) {
    if (!LayerScope.coveredOf(context)) {
      _keyboard = MediaQuery.viewInsetsOf(context).bottom;
    }
    return Padding(
      padding: EdgeInsets.only(bottom: _keyboard),
      child: widget.child,
    );
  }
}

/// Builds [builder] again only when [select] makes something else of the height of the
/// keyboard, for example whether it is open, and not on every frame of its animation.
class KeyboardSelect<T> extends StatefulWidget {
  const KeyboardSelect({
    super.key,
    required this.select,
    required this.builder,
  });

  final T Function(double height) select;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<KeyboardSelect<T>> createState() => _KeyboardSelectState<T>();
}

class _KeyboardSelectState<T> extends State<KeyboardSelect<T>> {
  ({T value, Widget child})? _built;

  @override
  void didUpdateWidget(KeyboardSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _built = null;
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.select(MediaQuery.viewInsetsOf(context).bottom);
    final built = _built;
    if (built != null && built.value == value) return built.child;
    // With a context of its own: what it depends on is no reason to build this again.
    final child = Builder(builder: (context) => widget.builder(context, value));
    _built = (value: value, child: child);
    return child;
  }
}

/// Space for the system bar at the bottom of a sheet. The keyboard covers that bar, so
/// the space goes away with it.
class SystemBarSpace extends StatelessWidget {
  const SystemBarSpace({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: math.max(
      0,
      MediaQuery.viewPaddingOf(context).bottom -
          MediaQuery.viewInsetsOf(context).bottom,
    ),
  );
}
