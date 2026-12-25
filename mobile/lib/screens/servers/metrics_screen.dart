import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import 'metric_chart_card.dart';

/// 7. Charts of one server.
class MetricsScreen extends ConsumerStatefulWidget {
  const MetricsScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<MetricsScreen> createState() => _MetricsScreenState();
}

class _MetricsScreenState extends ConsumerState<MetricsScreen> {
  MetricsRange _range = MetricsRange.day;

  @override
  Widget build(BuildContext context) {
    final provider = metricsProvider((
      serverId: widget.serverId,
      range: _range,
    ));
    final segment = Segment(
      options: const {
        MetricsRange.hour: Strings.rangeHour,
        MetricsRange.day: Strings.rangeDay,
        MetricsRange.week: Strings.rangeWeek,
      },
      selected: _range,
      onChanged: (range) => setState(() => _range = range),
    );
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleMetrics,
        onBack: () =>
            goBack(context, fallback: AppRoutes.server(widget.serverId)),
      ),
      tool: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.segmentTool),
          child: segment,
        ),
      ),
      builder: (context, padding) {
        final landscape = AppPage.hasHeaderRow(context);
        Widget page(List<Widget> cards, [List<Widget> trailing = const []]) =>
            AppPageColumns(
              padding: padding,
              leading: [if (!landscape) segment, ...cards],
              trailing: trailing,
            );

        return AutoRefresh(
          every: _range == MetricsRange.hour ? AutoRefresh.usual : null,
          edgeOffset: padding.top,
          onRefresh: () => ref.refresh(provider.future),
          child: Consumer(
            builder: (context, ref, _) => DataView(
              value: ref.watch(provider),
              errorTitle: Strings.metricsFailed,
              onRetry: () => ref.invalidate(provider),
              frame: (state) => page([state]),
              builder: (context, metrics) {
                if (metrics.points.isEmpty) return page(const [_empty]);
                Widget card(ChartedMetric metric) => MetricChartCard(
                  key: ValueKey(metric),
                  metric: metric,
                  metrics: metrics,
                  range: _range,
                  compact: landscape,
                );
                final cpu = card(ChartedMetric.cpu);
                final ram = card(ChartedMetric.ram);
                final disk = card(ChartedMetric.disk);
                final temperature = [
                  if (metrics.points.any((point) => point.tempMax != null))
                    card(ChartedMetric.temperature),
                ];
                return landscape
                    ? page([cpu, disk], [ram, ...temperature])
                    : page([cpu, ram, disk, ...temperature]);
              },
            ),
          ),
        );
      },
    );
  }

  static const _empty = FeedbackState.empty(
    icon: AppIcons.chartLine,
    title: Strings.noMetrics,
    message: Strings.noMetricsText,
  );
}
