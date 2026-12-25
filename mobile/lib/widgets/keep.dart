import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Builds [builder] again only when [value] changes.
///
/// A timed refresh brings new objects with mostly the same content. Around a card or a
/// row, this keeps everything that did not change from being built again. [value] needs
/// a useful `==` and has to contain all that [builder] uses, for example as a record;
/// lists are compared item by item. What comes from the context, such as the theme, is
/// followed as usual.
class Keep<T> extends StatefulWidget {
  const Keep({super.key, required this.value, required this.builder});

  final T value;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<Keep<T>> createState() => _KeepState<T>();
}

class _KeepState<T> extends State<Keep<T>> {
  Widget? _child;

  @override
  void didUpdateWidget(Keep<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSame(widget.value, oldWidget.value)) _child = null;
  }

  static bool _isSame(Object? a, Object? b) =>
      a is List && b is List ? listEquals(a, b) : a == b;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _child = null;
  }

  @override
  Widget build(BuildContext context) =>
      _child ??= widget.builder(context, widget.value);
}
