import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/theme/theme.dart';
import 'sliding_mark.dart';

/// A row of cards that is swiped sideways and always rests on one of them, with dots
/// below. All cards are as high as the highest one.
///
/// Every card needs a key. The one that is shown stays shown when the order changes,
/// when another one is removed and when the phone is rotated.
///
/// Builds all cards at once, so that they can be measured and a screen reader reaches
/// them. Swiping builds nothing but the dots. A card must not contain a `LayoutBuilder`.
class CardCarousel extends StatefulWidget {
  const CardCarousel({
    super.key,
    required this.cards,
    this.bleed = EdgeInsets.zero,
    this.onRest,
  }) : assert(cards.length > 0);

  final List<Widget> cards;

  /// How far cards are visible beside the row, up to the edge of the screen. The next
  /// card peeks in only where there is such a space on the right.
  final EdgeInsets bleed;

  /// Key of the card that the row has come to rest on after it was moved. Not called for
  /// the cards that it passes, nor when [cards] change.
  final ValueChanged<Key?>? onRest;

  @override
  State<CardCarousel> createState() => _CardCarouselState();
}

class _CardCarouselState extends State<CardCarousel> {
  final _controller = ScrollController();

  /// Key of the card at the place where the row rests or will rest.
  late final _shown = ValueNotifier<Key?>(widget.cards.first.key);

  /// The layout that the scroll offset belongs to.
  _Stops? _stops;
  int _index = 0;

  late final _physics = _CarouselPhysics(
    stops: () => _stops!,
    motion: () => AppMotion.enabledOf(context),
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_follow);
  }

  @override
  void dispose() {
    _controller.dispose();
    _shown.dispose();
    super.dispose();
  }

  void _follow() {
    _index = _stops!.nearest(_controller.offset);
    _shown.value = widget.cards[_index].key;
  }

  @override
  void didUpdateWidget(CardCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Without the card that was shown, the one that took its place.
    if (!widget.cards.any((card) => card.key == _shown.value)) {
      _shown.value =
          widget.cards[math.min(_index, widget.cards.length - 1)].key;
    }
  }

  /// Moves the row with the card that is shown, before anything is painted.
  void _apply(_Stops stops) {
    final before = _stops;
    final index = math.min(
      widget.cards.indexWhere((card) => card.key == _shown.value),
      stops.count - 1,
    );
    if (before != null &&
        _controller.hasClients &&
        (stops != before || index != _index)) {
      // A finger may be moving it at this moment.
      final moved = stops.stride == before.stride
          ? _controller.offset - before.offsetOf(_index)
          : 0.0;
      _controller.position.correctPixels(
        (stops.offsetOf(index) + moved).clamp(0.0, stops.end),
      );
    }
    _stops = stops;
    _index = index;
  }

  /// Tells where the row has come to rest. A finger that stops it on its way also ends
  /// the movement, but between two cards.
  bool _ended(ScrollEndNotification notification) {
    final stops = _stops!;
    final offset = notification.metrics.pixels;
    final index = stops.nearest(offset);
    if ((offset - stops.offsetOf(index)).abs() > 1) return false;
    final key = widget.cards[index].key;
    void tell() {
      if (mounted) widget.onRest?.call(key);
    }

    final scheduler = SchedulerBinding.instance;
    // A new layout can end a movement too, and nothing may change during it.
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => tell());
    } else {
      tell();
    }
    return false;
  }

  double _cardWidth(double width) =>
      widget.cards.length == 1 || widget.bleed.right == 0
      ? width
      : width + AppSpacing.edge - AppSizes.carouselPeek - _gap;

  static const _gap = AppSpacing.s12;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final cards = widget.cards;
      final width = _cardWidth(constraints.maxWidth);
      final stops = _Stops(
        stride: width + _gap,
        count: cards.length,
        end: math.max(
          0,
          cards.length * (width + _gap) - _gap - constraints.maxWidth,
        ),
      );
      _apply(stops);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.s12,
        children: [
          ClipRect(
            clipper: _BleedClipper(widget.bleed),
            child: NotificationListener<ScrollEndNotification>(
              onNotification: _ended,
              child: SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                physics: _physics,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: _gap,
                    children: [
                      for (final card in cards)
                        SizedBox(
                          key: card.key,
                          width: width,
                          child: RepaintBoundary(child: card),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (stops.count > 1)
            ValueListenableBuilder(
              valueListenable: _shown,
              builder: (context, shown, _) => PageDots(
                count: stops.count,
                active: math.min(
                  cards.indexWhere((card) => card.key == shown),
                  stops.count - 1,
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// The offsets at which the row rests: every card at the left edge, and the last one at
/// the right edge.
@immutable
class _Stops {
  const _Stops({required this.stride, required this.count, required this.end});

  /// From one card to the next.
  final double stride;
  final int count;

  /// The largest offset.
  final double end;

  double offsetOf(int index) => math.min(index * stride, end);

  int nearest(double offset) =>
      (offset / stride).round().clamp(0, count - 1).toInt();

  @override
  bool operator ==(Object other) =>
      other is _Stops &&
      stride == other.stride &&
      count == other.count &&
      end == other.end;

  @override
  int get hashCode => Object.hash(stride, count, end);
}

/// Lets the row come to rest only at one of its [stops]. A fling goes one card further.
///
/// Asks for its values, because a scroll view does not take over new physics of the same
/// type.
class _CarouselPhysics extends ScrollPhysics {
  const _CarouselPhysics({
    required this.stops,
    required this.motion,
    super.parent,
  });

  final _Stops Function() stops;

  /// Off with "Animasyonlar": the row jumps to its place.
  final bool Function() motion;

  @override
  _CarouselPhysics applyTo(ScrollPhysics? ancestor) => _CarouselPhysics(
    stops: stops,
    motion: motion,
    parent: buildParent(ancestor),
  );

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final stops = this.stops();
    final tolerance = toleranceFor(position);
    final further = velocity.abs() < tolerance.velocity
        ? 0.0
        : velocity.sign * stops.stride / 2;
    final target = stops.offsetOf(stops.nearest(position.pixels + further));
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return motion()
        ? ScrollSpringSimulation(
            spring,
            position.pixels,
            target,
            velocity,
            tolerance: tolerance,
          )
        : _Jump(target);
  }
}

class _Jump extends Simulation {
  _Jump(this.target);

  final double target;

  @override
  double x(double time) => target;

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => true;
}

/// Cuts the cards off at the sides, but not where the row may reach the screen edge.
class _BleedClipper extends CustomClipper<Rect> {
  const _BleedClipper(this.bleed);

  final EdgeInsets bleed;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-bleed.left, 0, size.width + bleed.right, size.height);

  @override
  bool shouldReclip(_BleedClipper oldClipper) => bleed != oldClipper.bleed;
}

/// Where in the row the shown card is. A screen reader counts the cards itself.
class PageDots extends StatelessWidget {
  const PageDots({super.key, required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.s8,
      runSpacing: AppSpacing.s8,
      children: [
        for (var i = 0; i < count; i++)
          SelectionFade(
            selected: i == active,
            builder: (_, amount) => Container(
              width: lerpDouble(
                AppSizes.carouselDot,
                AppSizes.carouselDotActive,
                amount,
              ),
              height: AppSizes.carouselDot,
              decoration: BoxDecoration(
                color: Color.lerp(colors.textTertiary, colors.accent, amount),
                borderRadius: AppRadii.full,
              ),
            ),
          ),
      ],
    );
  }
}
