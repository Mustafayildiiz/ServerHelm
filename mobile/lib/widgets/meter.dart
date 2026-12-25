import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

enum MeterLevel {
  normal,
  warning,
  error,

  /// Last known value of a server that is offline.
  offline;

  /// Below 80 normal, 80 to 90 warning, above 90 error (docs/17, `Card/Server`).
  factory MeterLevel.fromPercent(double? percent) => switch (percent) {
    null || < 80 => normal,
    <= 90 => warning,
    _ => error,
  };

  Color color(AppColors colors) => switch (this) {
    normal => colors.accent,
    warning => colors.warning,
    error => colors.error,
    offline => colors.neutral,
  };
}

/// `Meter`: 4 dp bar for a percentage. It says nothing to a screen reader, the
/// value has to be written next to it.
class Meter extends StatelessWidget {
  const Meter({super.key, required this.percent, this.level});

  /// 0 to 100; `null` leaves the bar empty.
  final double? percent;

  /// Defaults to [MeterLevel.fromPercent].
  final MeterLevel? level;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final level = this.level ?? MeterLevel.fromPercent(percent);
    return Container(
      height: AppSizes.meter,
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: AppRadii.full,
      ),
      child: FractionallySizedBox(
        widthFactor: ((percent ?? 0) / 100).clamp(0, 1).toDouble(),
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: level.color(colors),
            borderRadius: AppRadii.full,
          ),
        ),
      ),
    );
  }
}
