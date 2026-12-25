import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'list_group.dart';
import 'status_badge.dart';

/// `Gauge`: an open ring with a value in the middle, and the name and status of what it
/// measures below. [GaugeCard] puts several of them next to each other.
class Gauge extends StatelessWidget {
  const Gauge({
    super.key,
    required this.name,
    required this.value,
    required this.percent,
    required this.status,
    required this.semanticLabel,
    this.onTap,
  });

  final String name;

  /// Text in the middle, for example `%34`.
  final String value;

  /// Length of the arc from 0 to 100; `null` draws none.
  final double? percent;

  /// Its colour is also the colour of the arc: the ring shows how the server is, not
  /// how high the value is.
  final StatusBadge status;

  /// One sentence instead of the single texts.
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = status.kind.color(colors);
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.r14,
        child: SizedBox(
          width: AppSizes.gaugeWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.s4 / 2,
            children: [
              SizedBox(
                height: AppSizes.gaugeDial,
                width: AppSizes.gaugeWidth,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _GaugePainter(
                      share: ((percent ?? 0) / 100).clamp(0, 1).toDouble(),
                      track: colors.raised,
                      color: color,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: 2 * _GaugePainter.drop,
                      ),
                      child: Center(
                        child: SizedBox(
                          width:
                              AppSizes.gaugeRing -
                              AppSizes.gaugeStroke -
                              AppSpacing.s12,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(value, style: AppText.gauge.tabular),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.tab,
              ),
              Text(
                status.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppText.footnote.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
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

  /// The ring is open at the bottom, so its centre is a little below the middle.
  static const double drop = AppSpacing.s4;

  static const _start = math.pi * 3 / 4;
  static const _sweep = math.pi * 3 / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Rect.fromCircle(
      center: size.center(const Offset(0, drop)),
      radius: AppSizes.gaugeRing / 2,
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

/// Card with a row of [Gauge]s: up to three share the width, more scroll sideways and
/// the next one peeks in.
class GaugeCard extends StatelessWidget {
  const GaugeCard({super.key, required this.gauges});

  final List<Widget> gauges;

  static const _shared = 3;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fits =
              gauges.length <= _shared &&
              gauges.length * AppSizes.gaugeWidth <= constraints.maxWidth;
          if (fits) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: gauges,
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s12,
              children: gauges,
            ),
          );
        },
      ),
    );
  }
}
