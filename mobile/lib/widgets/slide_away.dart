import 'package:flutter/widgets.dart';

import '../core/theme/theme.dart';

/// Slides [child], which stands at the lower edge of the screen, out of it while
/// [isOpen] is false.
class SlideAway extends StatefulWidget {
  const SlideAway({
    super.key,
    required this.isOpen,
    this.distance = 1,
    required this.child,
  });

  final bool isOpen;

  /// How far it goes down, in heights of [child].
  final double distance;
  final Widget child;

  @override
  State<SlideAway> createState() => _SlideAwayState();
}

class _SlideAwayState extends State<SlideAway> {
  /// Out of sight. It is not drawn then: the blur of the menu would still cost time.
  late bool _isGone = !widget.isOpen;

  /// Stays as it was while it slides out: a bar must not count down to zero then.
  late Widget _child = widget.child;

  @override
  void didUpdateWidget(SlideAway oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isOpen) return;
    _isGone = false;
    _child = widget.child;
  }

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: _isGone,
    child: ExcludeSemantics(
      excluding: !widget.isOpen,
      child: IgnorePointer(
        ignoring: !widget.isOpen,
        child: AnimatedSlide(
          offset: widget.isOpen ? Offset.zero : Offset(0, widget.distance),
          duration: AppMotion.of(context, AppMotion.sheetExit),
          curve: AppMotion.curve,
          onEnd: () {
            if (!widget.isOpen) setState(() => _isGone = true);
          },
          // Out of sight nothing of it may go on, such as a spinner.
          child: _isGone ? widget.child : _child,
        ),
      ),
    ),
  );
}
