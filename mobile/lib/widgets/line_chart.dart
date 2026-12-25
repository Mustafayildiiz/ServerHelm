import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// One sample. [x] uses any increasing unit (for example epoch milliseconds);
/// a `null` [y] interrupts the line.
@immutable
class ChartPoint {
  const ChartPoint(this.x, this.y);

  final double x;
  final double? y;

  @override
  bool operator ==(Object other) =>
      other is ChartPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}

/// Splits [points] into uninterrupted runs: a line ends at a missing value and
/// where two samples are further apart than [maxGap].
List<List<Offset>> chartSegments(List<ChartPoint> points, {double? maxGap}) {
  final segments = <List<Offset>>[];
  double? previousX;
  for (final point in points) {
    final y = point.y;
    if (y == null) {
      previousX = null;
      continue;
    }
    final continues =
        previousX != null && (maxGap == null || point.x - previousX <= maxGap);
    if (!continues) segments.add([]);
    segments.last.add(Offset(point.x, y));
    previousX = point.x;
  }
  return segments;
}

/// `Chart/Line`: three grid lines, a 2 dp line and an axis with [axisLabels]
/// spread over the width.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.points,
    required this.axisLabels,
    required this.semanticLabel,
    this.minX,
    this.maxX,
    this.minY = 0,
    this.maxY = 100,
    this.maxGap,
    this.warning = false,
    this.compact = false,
  });

  final List<ChartPoint> points;

  /// Four labels, from left to right.
  final List<String> axisLabels;

  /// Spoken summary, for example "CPU, son 24 saat, şu an yüzde 34, en yüksek
  /// yüzde 92".
  final String semanticLabel;

  /// Range of the horizontal axis; defaults to the first and last point.
  final double? minX;
  final double? maxX;
  final double minY;
  final double maxY;

  /// Longest distance in [ChartPoint.x] that is still drawn as a line.
  final double? maxGap;

  /// Draws the line in `status/warning`.
  final bool warning;

  /// Lower, for two rows of cards in landscape.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: compact ? AppSpacing.s4 : AppSpacing.s8,
          children: [
            SizedBox(
              height: compact ? AppSizes.chartCompact : AppSizes.chart,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _LineChartPainter(
                    points: points,
                    maxGap: maxGap,
                    minX: minX ?? (points.isEmpty ? 0 : points.first.x),
                    maxX: maxX ?? (points.isEmpty ? 1 : points.last.x),
                    minY: minY,
                    maxY: maxY,
                    line: warning ? colors.warning : colors.accent,
                    grid: colors.chartGrid,
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.chartAxis),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final label in axisLabels)
                    Flexible(
                      child: Text(
                        label,
                        style: AppText.caption.tabular.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  const _LineChartPainter({
    required this.points,
    required this.maxGap,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.line,
    required this.grid,
  });

  final List<ChartPoint> points;
  final double? maxGap;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
  final Color line;
  final Color grid;

  static const _gridLines = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = AppSizes.border;
    const inset = AppSizes.border / 2;
    for (var i = 0; i < _gridLines; i++) {
      final y = inset + (size.height - AppSizes.border) * i / (_gridLines - 1);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final rangeX = maxX - minX;
    final rangeY = maxY - minY;
    // Keeps the full line width visible at the minimum and maximum.
    const pad = AppSizes.chartLine / 2;
    Offset place(Offset point) {
      final x = rangeX <= 0 ? 0.5 : (point.dx - minX) / rangeX;
      final y = rangeY <= 0 ? 0.5 : (point.dy - minY) / rangeY;
      return Offset(
        x.clamp(0, 1) * size.width,
        pad + (1 - y.clamp(0, 1)) * (size.height - 2 * pad),
      );
    }

    final linePaint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSizes.chartLine
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final segment in chartSegments(points, maxGap: maxGap)) {
      final first = place(segment.first);
      final path = Path()..moveTo(first.dx, first.dy);
      // A lone sample is drawn as a line of zero length, so it stays visible.
      if (segment.length == 1) path.lineTo(first.dx, first.dy);
      for (final point in segment.skip(1).map(place)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, linePaint);
    }
  }

  @override
  bool shouldRepaint(_LineChartPainter oldDelegate) =>
      minX != oldDelegate.minX ||
      maxX != oldDelegate.maxX ||
      minY != oldDelegate.minY ||
      maxY != oldDelegate.maxY ||
      maxGap != oldDelegate.maxGap ||
      line != oldDelegate.line ||
      grid != oldDelegate.grid ||
      !listEquals(points, oldDelegate.points);
}
