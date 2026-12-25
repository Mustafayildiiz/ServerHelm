import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/alert_providers.dart';
import '../../providers/app_providers.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import '../servers/metric_chart_card.dart';
import 'alert_parts.dart';

/// 24. One alert, which a push message opens too.
class AlertDetailScreen extends ConsumerStatefulWidget {
  const AlertDetailScreen({super.key, required this.alertId});

  final String alertId;

  @override
  ConsumerState<AlertDetailScreen> createState() => _AlertDetailScreenState();
}

class _AlertDetailScreenState extends ConsumerState<AlertDetailScreen> {
  String get _id => widget.alertId;

  Future<void> _refresh() {
    // An error of the chart stays in its card.
    ref.invalidate(metricsProvider);
    return ref.refresh(alertProvider(_id).future);
  }

  Future<void> _change(AlertAction action) => changeAlert(
    context,
    ref,
    _id,
    action,
    reload: () => ref.invalidate(alertProvider(_id)),
  );

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: GlassTopBar.detail(
      title: Strings.titleAlert,
      onBack: () => goBack(context, fallback: AppRoutes.alerts),
    ),
    builder: (context, padding) => AutoRefresh(
      edgeOffset: padding.top,
      onRefresh: _refresh,
      child: Consumer(
        builder: (context, ref, _) => DataView(
          value: ref.watch(alertProvider(_id)),
          errorTitle: Strings.alertFailed,
          onRetry: () => ref.invalidate(alertProvider(_id)),
          list: AppRoutes.alerts,
          frame: (state) => AppPageColumns(padding: padding, leading: [state]),
          builder: (context, alert) {
            final now = ref.watch(clockProvider)();
            final buttons = alertButtons(
              alert.id,
              AlertActions.of(alert),
              _change,
              resolveIsPrimary: true,
            );
            return AppPageColumns(
              padding: padding,
              leading: [
                AlertTile(alert: alert, now: now),
                _AlertInfo(alert: alert, now: now),
              ],
              trailing: [
                ?_chart(context, ref, alert, now),
                if (buttons.isNotEmpty)
                  Row(
                    spacing: AppSpacing.s12,
                    children: [
                      for (final button in buttons) Expanded(child: button),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  /// The values that the alert is about. `null` when there are none to show.
  Widget? _chart(
    BuildContext context,
    WidgetRef ref,
    Alert alert,
    DateTime now,
  ) {
    final range = chartRangeOf(alert, now);
    final metric = switch (alert.kind) {
      AlertKind.cpu => ChartedMetric.cpu,
      AlertKind.mem => ChartedMetric.ram,
      AlertKind.disk => ChartedMetric.disk,
      AlertKind.temp => ChartedMetric.temperature,
      _ => null,
    };
    if (range == null || metric == null) return null;
    final provider = metricsProvider((serverId: alert.serverId, range: range));
    final value = ref.watch(provider);
    final points = value.value?.points;
    if (points != null &&
        points.every((point) => metric.valueOf(point) == null)) {
      return null;
    }
    return DataView(
      value: value,
      errorTitle: Strings.metricsFailed,
      onRetry: () => ref.invalidate(provider),
      list: null,
      builder: (context, metrics) => MetricChartCard(
        metric: metric,
        metrics: metrics,
        range: range,
        compact: AppPage.hasHeaderRow(context),
      ),
    );
  }
}

class _AlertInfo extends StatelessWidget {
  const _AlertInfo({required this.alert, required this.now});

  final Alert alert;
  final DateTime now;

  @override
  Widget build(BuildContext context) => ListGroup(
    children: [
      SettingRow(
        icon: AppIcons.hardDrives,
        label: Strings.alertServer,
        value: alert.serverName,
        onTap: () => context.push(AppRoutes.server(alert.serverId)),
      ),
      if (alert.serviceId case final serviceId?)
        SettingRow(
          icon: AppIcons.hardDrives,
          label: Strings.alertService,
          value: alert.serviceName ?? noValue,
          onTap: () => context.push(AppRoutes.service(serviceId)),
        ),
      SettingRow(
        icon: AppIcons.cpu,
        label: Strings.alertKind,
        value: alertKindLabel(alert.kind),
      ),
      if (alert.kind.isMetric)
        SettingRow(
          icon: AppIcons.warning,
          label: Strings.alertValue,
          value: Strings.thresholdAndValue(
            formatThreshold(alert.kind, alert.threshold),
            formatThreshold(alert.kind, alert.value?.round()),
          ),
        ),
      SettingRow(
        icon: AppIcons.clock,
        label: Strings.alertStart,
        value: Strings.withDetail(
          formatClock(alert.openedAt),
          formatElapsed(alert.openedAt, now),
        ),
      ),
      if (alert.acknowledgedAt case final time?)
        SettingRow(
          icon: AppIcons.check,
          label: Strings.alertAcknowledgedBy,
          value: Strings.withDetail(
            // The account may be gone.
            alert.acknowledgedBy?.displayName ?? noValue,
            formatElapsed(time, now),
          ),
        ),
      if (alert.resolvedAt case final time?)
        SettingRow(
          icon: AppIcons.checkCircle,
          label: Strings.alertResolvedBy,
          value: Strings.withDetail(
            alert.resolvedBy?.displayName ?? Strings.bySystem,
            formatElapsed(time, now),
          ),
        ),
    ],
  );
}
