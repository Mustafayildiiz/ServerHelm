import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../widgets/widgets.dart';

/// A value of `GET /servers/{id}/metrics` with its own chart (docs/17, 7).
enum ChartedMetric {
  cpu(AppIcons.cpu, Strings.cpu),
  ram(AppIcons.memory, Strings.ram),
  disk(AppIcons.hardDrives, Strings.disk),
  temperature(AppIcons.thermometer, Strings.temperature);

  const ChartedMetric(this.icon, this.label);

  final IconData icon;
  final String label;

  /// Values from here on are drawn in the warning colour.
  double get _warnsAt => this == temperature ? 75 : 80;

  /// What the line shows.
  double? valueOf(MetricPoint point) => switch (this) {
    cpu => point.cpuAvg,
    ram => point.memAvg,
    disk => point.diskMax,
    temperature => point.tempMax,
  };

  /// The highest value within [point].
  double? _peakOf(MetricPoint point) => switch (this) {
    cpu => point.cpuMax,
    ram => point.memMax,
    disk || temperature => valueOf(point),
  };

  String _format(double? value) =>
      this == temperature ? formatTemperature(value) : formatPercent(value);

  String _speak(double? value) => switch (value) {
    null => Strings.spokenUnknown,
    final value when this == temperature => Strings.spokenDegrees(value),
    final value => Strings.spokenPercent(value),
  };
}

/// `Card/Metric` of one [metric]. [metrics] must have points.
class MetricChartCard extends ConsumerWidget {
  const MetricChartCard({
    super.key,
    required this.metric,
    required this.metrics,
    required this.range,
    this.compact = false,
  }) : onTap = null;

  /// The CPU of the last 24 hours on screen 3. The line never has the warning colour.
  const MetricChartCard.overview({
    super.key,
    required this.metrics,
    required VoidCallback this.onTap,
  }) : metric = ChartedMetric.cpu,
       range = MetricsRange.day,
       compact = true;

  final ChartedMetric metric;
  final Metrics metrics;
  final MetricsRange range;

  /// For two rows of cards in landscape.
  final bool compact;
  final VoidCallback? onTap;

  static const _axisLabels = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = metrics.points;
    // The whole range, so that missing values at its end stay visible. The clock of the
    // phone may be behind the one of the server.
    // It moves on with the points and not with every refresh: without new values the
    // chart stays as it is.
    final step = math.max(metrics.bucket.inMilliseconds, 1);
    final clock = ref.watch(clockProvider)().millisecondsSinceEpoch;
    final now = DateTime.fromMillisecondsSinceEpoch(clock - clock % step);
    final end = points.last.time.isAfter(now) ? points.last.time : now;
    final start = end.subtract(range.length);

    final values = [for (final point in points) ?metric.valueOf(point)];
    final current = metric.valueOf(points.last);
    final peak = points
        .map(metric._peakOf)
        .nonNulls
        .fold<double?>(
          null,
          (highest, value) => math.max(highest ?? value, value),
        );
    final (low, high) = metric == ChartedMetric.temperature && values.isNotEmpty
        ? (values.reduce(math.min) - 5, values.reduce(math.max) + 5)
        : (0.0, 100.0);

    final chart = LineChart(
      points: [
        for (final point in points)
          ChartPoint(_position(point.time), metric.valueOf(point)),
      ],
      minX: _position(start),
      maxX: _position(end),
      minY: low,
      maxY: high,
      maxGap: metrics.bucket.inMilliseconds * 2,
      compact: compact,
      warning: onTap == null && current != null && current >= metric._warnsAt,
      axisLabels: [
        for (var i = 0; i < _axisLabels; i++)
          _axisLabel(start.add(range.length * (i / (_axisLabels - 1)))),
      ],
      semanticLabel: Strings.chartSummary(
        metric: metric.label,
        range: switch (range) {
          MetricsRange.hour => Strings.spokenHour,
          MetricsRange.day => Strings.spokenDay,
          MetricsRange.week => Strings.spokenWeek,
        },
        now: metric._speak(current),
        highest: metric._speak(peak),
      ),
    );
    return switch (onTap) {
      null => MetricCard(
        icon: metric.icon,
        label: metric.label,
        value: metric._format(current),
        chart: chart,
      ),
      final onTap => MetricCard.overview(
        icon: metric.icon,
        label: Strings.cpuLastDay,
        value: Strings.highest(metric._format(peak)),
        chart: chart,
        onTap: onTap,
      ),
    };
  }

  String _axisLabel(DateTime time) =>
      range == MetricsRange.week ? formatDay(time) : formatClock(time);

  static double _position(DateTime time) =>
      time.millisecondsSinceEpoch.toDouble();
}
