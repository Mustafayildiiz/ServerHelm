import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'line_chart.dart';
import 'list_group.dart';

/// `Card/Metric`: icon, name and current value above a [LineChart].
class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.chart,
  });

  final IconData icon;
  final String label;

  /// Formatted value, for example `%34`.
  final String value;
  final LineChart chart;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.textSecondary;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s12,
        children: [
          Row(
            spacing: AppSpacing.s8,
            children: [
              Icon(icon, color: color),
              Expanded(
                child: Text(
                  label,
                  style: AppText.footnoteStrong.copyWith(color: color),
                ),
              ),
              Text(value, style: AppText.title),
            ],
          ),
          chart,
        ],
      ),
    );
  }
}
