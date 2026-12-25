import 'package:flutter/widgets.dart';

/// Counts the sheets, dialogs and context menus that are on the screen, including
/// those that are still sliding out. `AppFrame` mounts it above the navigator.
///
/// While one is open, everything below stays as it is: the menu drops its blur, which
/// would be computed again on every frame of the slide, and pages ignore the keyboard.
class LayerScope extends StatefulWidget {
  const LayerScope({super.key, required this.child});

  final Widget child;

  /// True while a layer covers [context]. Not meant for the inside of a layer.
  static bool coveredOf(BuildContext context) =>
      (context
              .dependOnInheritedWidgetOfExactType<_LayerCount>()
              ?.notifier!
              .value ??
          0) >
      0;

  /// Counts [route] until its closing transition is over.
  static void add(BuildContext context, TransitionRoute<Object?> route) {
    final count = context
        .getInheritedWidgetOfExactType<_LayerCount>()
        ?.notifier;
    if (count == null) return;
    count.value++;
    route.completed.whenComplete(() => count.value--).ignore();
  }

  @override
  State<LayerScope> createState() => _LayerScopeState();
}

class _LayerScopeState extends State<LayerScope> {
  /// Not disposed: a route that ends together with the app reports back afterwards.
  final _count = ValueNotifier(0);

  @override
  Widget build(BuildContext context) =>
      _LayerCount(notifier: _count, child: widget.child);
}

class _LayerCount extends InheritedNotifier<ValueNotifier<int>> {
  const _LayerCount({required super.notifier, required super.child});
}
