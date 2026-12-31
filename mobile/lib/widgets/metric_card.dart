import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'alert_row.dart';
import 'line_chart.dart';
import 'list_group.dart';

/// `Card/Metric`: icon, name and current value above a [LineChart].
/// It is compact when the chart is.
class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.chart,
  }) : onTap = null;

  /// The card of the overview: the value is small, and the card opens something. [chart]
  /// has to be a compact one; its text is what a screen reader says.
  const MetricCard.overview({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.chart,
    required VoidCallback this.onTap,
  });

  final IconData icon;
  final String label;

  /// Formatted value, for example `%34`.
  final String value;
  final LineChart chart;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.textSecondary;
    final isOverview = onTap != null;
    final isDense = chart.compact && !isOverview;
    return SurfaceCard(
      onTap: onTap,
      semanticLabel: isOverview ? chart.semanticLabel : null,
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.s16,
        vertical: isDense ? AppSpacing.s12 : AppSpacing.s16,
      ),
      child: ExcludeSemantics(
        excluding: isOverview,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: isDense ? AppSpacing.s8 : AppSpacing.s12,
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
                Text(
                  value,
                  style: (isOverview ? AppText.footnoteStrong : AppText.title)
                      .tabular,
                ),
                if (isOverview) const RowCaret(),
              ],
            ),
            chart,
          ],
        ),
      ),
    );
  }
}
