import 'dart:math' as math;
import 'dart:ui' as ui show lerpDouble;

import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// Where the mark of a choice is. Both edges count in options: at rest on the third one
/// they are 2, and in the middle of a slide they differ.
typedef MarkEdges = ({double start, double end});

/// How much of option [index] the mark covers, between 0 and 1.
double markCoverage(MarkEdges mark, int index) =>
    (math.min(mark.end, index) - math.max(mark.start, index) + 1)
        .clamp(0, 1)
        .toDouble();

/// The mark of a single choice, which slides to the new option instead of jumping. It
/// moves like the lens of the menu: the edge that goes ahead is quicker, so the mark
/// stretches like a drop and pulls itself together again.
///
/// Give the widget a [GlobalKey] if its page puts it into another list after a choice.
class SlidingMark extends StatefulWidget {
  const SlidingMark({
    super.key,
    required this.index,
    required this.painter,
    required this.builder,
    this.drag,
  });

  /// The selected option.
  final int index;

  /// Draws the mark below the options.
  final CustomPainter Function(MarkEdges mark) painter;

  /// The options. Their colours follow the mark, see [markCoverage].
  final Widget Function(BuildContext context, MarkEdges mark) builder;

  /// Lets a finger pull the mark. `null` allows taps only.
  final MarkDrag? drag;

  @override
  State<SlidingMark> createState() => _SlidingMarkState();
}

@immutable
class MarkDrag {
  const MarkDrag({
    required this.count,
    required this.stride,
    required this.onSelected,
  });

  /// Number of options.
  final int count;

  /// Distance between two options when all of them are [width] wide.
  final double Function(double width) stride;
  final ValueChanged<int> onSelected;
}

class _SlidingMarkState extends State<SlidingMark>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.markTrail,
    value: 1,
  );

  /// Where the current slide started: what was on the screen, not an option.
  late MarkEdges _from = _rest(widget.index);

  static MarkEdges _rest(num index) =>
      (start: index.toDouble(), end: index.toDouble());

  MarkEdges _edges(int index) {
    if (_controller.isCompleted) return _rest(index);
    final time = AppMotion.markTrail * _controller.value;
    double progress(Duration duration) => AppMotion.emphasized.transform(
      (time.inMicroseconds / duration.inMicroseconds).clamp(0, 1),
    );
    final lead = progress(AppMotion.markLead);
    final trail = progress(AppMotion.markTrail);
    final forward = 2 * index > _from.start + _from.end;
    return (
      start: ui.lerpDouble(_from.start, index, forward ? trail : lead)!,
      end: ui.lerpDouble(_from.end, index, forward ? lead : trail)!,
    );
  }

  /// Holds the mark at [from] and lets it go after this frame. The choice may build the
  /// whole app again, and the time that takes must not be cut from the slide.
  void _slide(MarkEdges from) {
    if (!AppMotion.enabledOf(context)) {
      _controller.value = 1;
      return;
    }
    _from = from;
    _controller.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_dragging) _controller.forward();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didUpdateWidget(SlidingMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    _dragging = false;
    _slide(_edges(oldWidget.index));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enabledOf(context) && !_dragging) _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Pulling. The mark keeps its distance to the finger.

  bool _dragging = false;

  double get _middle => (_from.start + _from.end) / 2;

  void _pull(DragUpdateDetails details) {
    final drag = widget.drag;
    final width = context.size?.width;
    if (drag == null || width == null) return;
    final at = _dragging ? _from : _edges(widget.index);
    final middle =
        (at.start + at.end) / 2 + details.delta.dx / drag.stride(width);
    setState(() {
      _dragging = true;
      _from = _rest(middle.clamp(0, drag.count - 1));
      _controller.value = 0;
    });
  }

  void _release() {
    if (!_dragging) return;
    _dragging = false;
    final nearest = _middle.round();
    _slide(_from);
    if (nearest != widget.index) widget.drag?.onSelected(nearest);
  }

  @override
  Widget build(BuildContext context) {
    final marked = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final mark = _edges(widget.index);
          return CustomPaint(
            painter: widget.painter(mark),
            child: widget.builder(context, mark),
          );
        },
      ),
    );
    if (widget.drag == null) return marked;
    return GestureDetector(
      // A screen reader selects an option directly.
      excludeFromSemantics: true,
      onHorizontalDragUpdate: _pull,
      onHorizontalDragEnd: (_) => _release(),
      onHorizontalDragCancel: _release,
      child: marked,
    );
  }
}

/// A pill from one option to another, [inset] away from the outer edges.
class MarkPainter extends CustomPainter {
  const MarkPainter({
    required this.mark,
    required this.color,
    required this.count,
    this.gap = 0,
    this.extent,
    this.inset = EdgeInsets.zero,
    this.stroke,
  });

  final MarkEdges mark;
  final Color color;

  /// Number of equal options.
  final int count;

  /// Space between options that share the width.
  final double gap;

  /// Width of options that do not. They are spread over the width instead of the [gap].
  final double? extent;
  final EdgeInsets inset;

  /// Width of the line; `null` fills the pill.
  final double? stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final area = inset.deflateRect(Offset.zero & size);
    final width = extent ?? (area.width - gap * (count - 1)) / count;
    final stride = (area.width - width) / (count - 1);
    final pill = Rect.fromLTRB(
      area.left + mark.start * stride,
      area.top,
      area.left + mark.end * stride + width,
      area.bottom,
    );
    final paint = Paint()..color = color;
    final line = stroke;
    if (line != null) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = line;
    }
    final shape = line == null ? pill : pill.deflate(line / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(shape, Radius.circular(shape.shortestSide / 2)),
      paint,
    );
  }

  @override
  bool shouldRepaint(MarkPainter oldDelegate) =>
      mark != oldDelegate.mark ||
      color != oldDelegate.color ||
      count != oldDelegate.count ||
      gap != oldDelegate.gap ||
      extent != oldDelegate.extent ||
      inset != oldDelegate.inset ||
      stroke != oldDelegate.stroke;
}

/// Builds something that is selected or not, and gives the way between both as a number
/// from 0 to 1. Mix the colours of the current palette with it. Animating a colour would
/// show the old palette for a moment after the theme changed.
class SelectionFade extends StatelessWidget {
  const SelectionFade({
    super.key,
    required this.selected,
    required this.builder,
  });

  final bool selected;
  final Widget Function(BuildContext context, double amount) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: selected ? 1 : 0),
    duration: AppMotion.of(context, AppMotion.enterDuration),
    curve: AppMotion.curve,
    builder: (context, amount, _) => builder(context, amount),
  );
}
