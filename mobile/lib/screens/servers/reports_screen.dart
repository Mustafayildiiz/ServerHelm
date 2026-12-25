import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';

/// 15. What happened on one server in the last 7, 30 or 90 days.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  static const _periods = [7, 30, 90];

  int _days = 30;

  @override
  Widget build(BuildContext context) {
    final provider = reportProvider((serverId: widget.serverId, days: _days));
    final segment = Segment(
      options: {for (final days in _periods) days: Strings.days(days)},
      selected: _days,
      onChanged: (days) => setState(() => _days = days),
    );
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleReports,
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
        Widget page(List<Widget> leading, [List<Widget> trailing = const []]) =>
            AppPageColumns(
              padding: padding,
              leading: [
                if (!AppPage.hasHeaderRow(context)) segment,
                ...leading,
              ],
              trailing: trailing,
            );

        return AutoRefresh(
          edgeOffset: padding.top,
          onRefresh: () => ref.refresh(provider.future),
          child: Consumer(
            builder: (context, ref, _) => DataView(
              value: ref.watch(provider),
              errorTitle: Strings.reportFailed,
              onRetry: () => ref.invalidate(provider),
              frame: (state) => page([state]),
              builder: (context, report) =>
                  page(_numbers(report), [_DailyCommandsCard(report)]),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _numbers(Report report) => [
    StatCardRow(
      cards: [
        StatCard(
          label: Strings.availability,
          value: formatAvailability(report.uptimePct),
          caption: report.uptimePct == null
              ? Strings.noReportData
              : Strings.lastDays(report.days),
        ),
        StatCard(
          label: Strings.commandCount,
          value: '${report.commands.total}',
          caption: Strings.deniedCount(report.commands.denied),
        ),
      ],
    ),
    StatCardRow(
      cards: [
        StatCard(
          label: Strings.openedAlerts,
          value: '${report.alerts.opened}',
          caption: Strings.resolvedCount(report.alerts.resolved),
        ),
        StatCard(
          label: Strings.offlineTime,
          value: formatTotalTime(report.offline),
          caption: Strings.totalTime,
        ),
      ],
    ),
  ];
}

/// The commands of every day as a line.
class _DailyCommandsCard extends StatelessWidget {
  const _DailyCommandsCard(this.report);

  final Report report;

  static const _axisLabels = 4;

  @override
  Widget build(BuildContext context) {
    final days = report.dailyCommands;
    final highest = days.fold(
      0,
      (highest, day) => math.max(highest, day.count),
    );
    return MetricCard(
      icon: AppIcons.chartLine,
      label: Strings.dailyCommands,
      // Not the sum of the days: the period starts before the first of them.
      value: '${report.commands.total}',
      chart: LineChart(
        points: [
          for (final (index, day) in days.indexed)
            ChartPoint(index.toDouble(), day.count.toDouble()),
        ],
        // Without any command the line is at the bottom, not in the middle.
        maxY: math.max(1, highest).toDouble(),
        axisLabels: [
          if (days.isNotEmpty)
            for (var i = 0; i < _axisLabels; i++)
              _dayLabel(
                days[(i * (days.length - 1) / (_axisLabels - 1)).round()].date,
              ),
        ],
        semanticLabel: Strings.dailyCommandsSummary(
          days: report.days,
          total: report.commands.total,
          highest: highest,
        ),
      ),
    );
  }

  /// [date] is a day of the calendar at 00:00 UTC. As a moment it would be the day before
  /// in the west.
  static String _dayLabel(DateTime date) =>
      formatDay(DateTime(date.year, date.month, date.day));
}
