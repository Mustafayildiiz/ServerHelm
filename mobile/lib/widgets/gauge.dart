import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme/theme.dart';
import 'meter.dart';

/// `Gauge`: a [Meter] as an open ring, with the value in the middle and its [label] in
/// the opening below.
class Gauge extends StatelessWidget {
  const Gauge({
    super.key,
    required this.label,
    required this.percent,
    this.level,
  });

  final String label;

  /// 0 to 100; `null` draws no arc and is written as "-".
  final double? percent;

  /// Defaults to [MeterLevel.fromPercent].
  final MeterLevel? level;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final level = this.level ?? MeterLevel.fromPercent(percent);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: MeterFill(
            percent: percent,
            builder: (_, share, child) => CustomPaint(
              painter: _GaugePainter(
                share: share,
                track: colors.raised,
                color: level.color(colors),
              ),
              child: child,
            ),
            child: Container(
              width: AppSizes.gaugeRing,
              height: AppSizes.gaugeDial,
              // The middle of the ring is below the middle of what is drawn of it.
              padding: const EdgeInsets.fromLTRB(
                _textInset,
                AppSizes.gaugeRing - AppSizes.gaugeDial,
                _textInset,
                0,
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatPercent(percent),
                  style: AppText.gauge.tabular,
                ),
              ),
            ),
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: AppText.footnote.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }

  static const double _textInset = AppSizes.gaugeStroke + AppSpacing.s4;
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.share,
    required this.track,
    required this.color,
  });

  final double share;
  final Color track;
  final Color color;

  static const _start = math.pi * 3 / 4;
  static const _sweep = math.pi * 3 / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Rect.fromCircle(
      center: Offset(size.width / 2, AppSizes.gaugeRing / 2),
      radius:
          (math.min(size.width, AppSizes.gaugeRing) - AppSizes.gaugeStroke) / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSizes.gaugeStroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(ring, _start, _sweep, false, paint..color = track);
    if (share > 0) {
      canvas.drawArc(ring, _start, _sweep * share, false, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter oldDelegate) =>
      share != oldDelegate.share ||
      track != oldDelegate.track ||
      color != oldDelegate.color;
}
