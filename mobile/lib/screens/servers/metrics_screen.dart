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
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleMetrics,
        onBack: () =>
            goBack(context, fallback: AppRoutes.server(widget.serverId)),
      ),
      builder: (context, padding) {
        Widget page(List<Widget> cards, [List<Widget> trailing = const []]) =>
            AppPageColumns(
              padding: padding,
              leading: [
                Segment(
                  options: const {
                    MetricsRange.hour: Strings.rangeHour,
                    MetricsRange.day: Strings.rangeDay,
                    MetricsRange.week: Strings.rangeWeek,
                  },
                  selected: _range,
                  onChanged: (range) => setState(() => _range = range),
                ),
                ...cards,
              ],
              trailing: trailing,
            );

        return AutoRefresh(
          every: _range == MetricsRange.hour ? AutoRefresh.usual : null,
          edgeOffset: padding.top,
          onRefresh: () => ref.refresh(provider.future),
          child: DataView(
            value: ref.watch(provider),
            errorTitle: Strings.metricsFailed,
            onRetry: () => ref.invalidate(provider),
            frame: (state) => page([state]),
            builder: (context, metrics) {
              if (metrics.points.isEmpty) {
                return page(const [
                  FeedbackState.empty(
                    icon: AppIcons.chartLine,
                    title: Strings.noMetrics,
                    message: Strings.noMetricsText,
                  ),
                ]);
              }
              Widget card(ChartedMetric metric) => MetricChartCard(
                key: ValueKey(metric),
                metric: metric,
                metrics: metrics,
                range: _range,
              );
              final hasTemperature = metrics.points.any(
                (point) => point.tempMax != null,
              );
              final cpu = card(ChartedMetric.cpu);
              final ram = card(ChartedMetric.ram);
              final disk = card(ChartedMetric.disk);
              final temperature = [
                if (hasTemperature) card(ChartedMetric.temperature),
              ];
              return MediaQuery.orientationOf(context) == Orientation.landscape
                  ? page([cpu, ...temperature], [ram, disk])
                  : page([cpu, ram, disk, ...temperature]);
            },
          ),
        );
      },
    );
  }
}
