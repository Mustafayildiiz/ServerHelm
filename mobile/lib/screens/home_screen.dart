import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/routes.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../models/models.dart';
import '../providers/app_providers.dart';
import '../providers/server_providers.dart';
import '../widgets/widgets.dart';
import 'labels.dart';
import 'root_top_bar.dart';
import 'servers/server_management.dart';
import 'servers/server_summary_card.dart';

/// 3. Processor load and health of all servers, open alerts and the servers themselves.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with ServerManagement<HomeScreen> {
  static final _servers = serversProvider(allServers);

  Future<void> _refresh() {
    ref.invalidate(unreadCountProvider);
    return Future.wait([
      ref.refresh(_servers.future),
      ref.refresh(latestAlertsProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: rootTopBar(context, ref, title: Strings.navHome),
    tool: const _GaugeNoteTool(),
    builder: (context, padding) => AutoRefresh(
      every: AutoRefresh.usual,
      edgeOffset: padding.top,
      onRefresh: _refresh,
      child: Consumer(
        builder: (context, ref, _) => DataView(
          value: ref.watch(_servers),
          errorTitle: Strings.serversFailed,
          onRetry: () => ref.invalidate(_servers),
          frame: (state) => AppPageColumns(padding: padding, leading: [state]),
          builder: (context, servers) =>
              _content(context, ref, padding, servers),
        ),
      ),
    ),
  );

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    EdgeInsets padding,
    List<Server> servers,
  ) {
    // Loaded together with the servers and not after them.
    final alerts = ref.watch(latestAlertsProvider);
    if (servers.isEmpty) {
      return AppPageColumns(padding: padding, leading: [_noServers(context)]);
    }
    final landscape = AppPage.hasHeaderRow(context);
    final gauges = [
      GaugeCard(
        gauges: [
          for (final server in servers)
            _ServerGauge(key: ValueKey(server.id), server),
        ],
      ),
      if (!landscape) const _GaugeNote(),
    ];
    final cards = [
      const SectionHeader(Strings.navServers),
      for (final server in servers)
        ServerSummaryCard(
          key: ValueKey(server.id),
          server: server,
          showCpu: false,
          onTap: () => context.push(AppRoutes.server(server.id)),
          onEdit: () => editServer(server),
        ),
    ];
    final alertCount = servers.fold(
      0,
      (sum, server) => sum + server.openAlertCount,
    );
    final alertSection = [
      if (alertCount > 0 && (alerts.value?.isNotEmpty ?? true)) ...[
        _AlertsHeader(
          count: alertCount,
          shown: alerts.value?.length ?? alertCount,
        ),
        DataView(
          value: alerts,
          errorTitle: Strings.alertsFailed,
          onRetry: () => ref.invalidate(latestAlertsProvider),
          builder: (_, alerts) => _Alerts(alerts),
        ),
      ],
    ];
    return switch ((landscape, alertSection.isEmpty)) {
      (false, _) => AppPageColumns(
        padding: padding,
        leading: [...gauges, ...alertSection, ...cards],
      ),
      (true, true) => AppPageColumns(
        padding: padding,
        leading: gauges,
        trailing: cards,
      ),
      (true, false) => AppPageColumns(
        padding: padding,
        leading: [...gauges, ...cards],
        trailing: alertSection,
      ),
    };
  }

  Widget _noServers(BuildContext context) => FeedbackState.empty(
    icon: AppIcons.hardDrives,
    title: Strings.noServers,
    message: Strings.noServersText,
    actionLabel: Strings.titleAddServer,
    onAction: () => context.push(AppRoutes.addServer),
  );
}

/// Load of the processor, coloured by the health of the server.
class _ServerGauge extends StatelessWidget {
  const _ServerGauge(this.server, {super.key});

  final Server server;

  @override
  Widget build(BuildContext context) => Keep(
    value: (
      id: server.id,
      name: server.name,
      health: server.health,
      cpu: server.latestMetrics?.cpuPct,
    ),
    builder: (context, shown) {
      final status = healthBadge(shown.health);
      final isOff =
          shown.health == ServerHealth.offline ||
          shown.health == ServerHealth.pending;
      final cpu = isOff ? null : shown.cpu;
      return Gauge(
        name: shown.name,
        value: isOff ? Strings.gaugeOff : formatPercent(cpu),
        percent: cpu,
        status: status,
        semanticLabel: Strings.gaugeSummary(shown.name, status.label, cpu),
        onTap: () => context.push(AppRoutes.server(shown.id)),
      );
    },
  );
}

class _GaugeNote extends StatelessWidget {
  const _GaugeNote();

  static const TextStyle _style = AppText.footnote;

  @override
  Widget build(BuildContext context) => Text(
    Strings.gaugeNote,
    style: _style.copyWith(color: context.colors.textSecondary),
  );
}

/// The note in the header row. Left out where it does not fit on one line.
class _GaugeNoteTool extends ConsumerWidget {
  const _GaugeNoteTool();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasServers = ref.watch(
      serversProvider(allServers)
          .select((servers) => servers.value?.isNotEmpty ?? false),
    );
    if (!hasServers) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) =>
          measureTextWidth(context, Strings.gaugeNote, _GaugeNote._style) >
              constraints.maxWidth
          ? const SizedBox.shrink()
          : const _GaugeNote(),
    );
  }
}

class _AlertsHeader extends StatelessWidget {
  const _AlertsHeader({required this.count, required this.shown});

  final int count;
  final int shown;

  @override
  Widget build(BuildContext context) {
    return SectionHeader(
      Strings.openAlerts(count),
      trailing: count > shown
          ? AppLink.small(
              label: Strings.all,
              onPressed: () => context.go(AppRoutes.alerts),
            )
          : null,
    );
  }
}

class _Alerts extends ConsumerWidget {
  const _Alerts(this.alerts);

  final List<Alert> alerts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppPage.hasHeaderRow(context) ? AppSpacing.s12 : AppSpacing.s16,
      children: [
        for (final alert in alerts)
          Keep(
            key: ValueKey(alert.id),
            value: (
              id: alert.id,
              severity: alert.severity,
              title: alert.title,
              subtitle: Strings.alertSubtitle(
                alert.serverName,
                formatElapsed(alert.openedAt, now),
              ),
            ),
            builder: (context, shown) {
              final (kind, severity) = severityLabel(shown.severity);
              return AlertRow(
                kind: kind,
                severity: severity,
                title: shown.title,
                subtitle: shown.subtitle,
                onTap: () => context.push(AppRoutes.alert(shown.id)),
              );
            },
          ),
      ],
    );
  }
}
