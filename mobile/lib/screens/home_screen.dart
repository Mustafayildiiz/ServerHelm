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
import 'servers/server_list_screen.dart';
import 'servers/server_summary_card.dart';

/// 3. Health of all servers, open alerts and the servers themselves.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) {
    ref.invalidate(unreadCountProvider);
    return Future.wait([
      ref.refresh(serversProvider(allServers).future),
      ref.refresh(latestAlertsProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Loaded together with the servers and not after them.
    final alerts = ref.watch(latestAlertsProvider);
    const title = PageTitle(Strings.navHome);

    return AppPage(
      topBar: rootTopBar(context, ref),
      builder: (context, padding) => AutoRefresh(
        every: AutoRefresh.usual,
        edgeOffset: padding.top,
        onRefresh: () => _refresh(ref),
        child: DataView(
          value: ref.watch(serversProvider(allServers)),
          errorTitle: Strings.serversFailed,
          onRetry: () => ref.invalidate(serversProvider(allServers)),
          frame: (state) =>
              AppPageColumns(padding: padding, leading: [title, state]),
          builder: (context, servers) {
            if (servers.isEmpty) {
              return AppPageColumns(
                padding: padding,
                leading: [title, _noServers(context)],
              );
            }
            final alertCount = servers.fold(
              0,
              (sum, server) => sum + server.openAlertCount,
            );
            return AppPageColumns(
              padding: padding,
              leading: [
                title,
                const SectionHeader(Strings.serverHealth),
                _HealthCard(servers),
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
              ],
              trailing: [
                const SectionHeader(Strings.navServers),
                for (final server in servers)
                  ServerSummaryCard(
                    key: ValueKey(server.id),
                    server: server,
                    onTap: () => context.push(AppRoutes.server(server.id)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _noServers(BuildContext context) => FeedbackState.empty(
    icon: AppIcons.hardDrives,
    title: Strings.noServers,
    message: Strings.noServersText,
    actionLabel: Strings.titleAddServer,
    onAction: () => context.push(AppRoutes.addServer),
  );
}

/// How many servers have each health. A row opens the list with that filter.
class _HealthCard extends StatelessWidget {
  const _HealthCard(this.servers);

  final List<Server> servers;

  int _count(ServerHealth health) =>
      servers.where((server) => server.health == health).length;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
      child: Column(
        children: [
          for (final health in [
            ServerHealth.ok,
            ServerHealth.warning,
            ServerHealth.offline,
            if (_count(ServerHealth.pending) > 0) ServerHealth.pending,
          ])
            TappableSurface(
              onTap: () => context.go(
                AppRoutes.servers,
                extra: ServerListRequest.filter(health),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: AppSizes.touch),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: AppSpacing.s16,
                  children: [
                    Flexible(child: healthBadge(health)),
                    Text('${_count(health)}', style: AppText.title),
                  ],
                ),
              ),
            ),
        ],
      ),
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
      spacing: AppSpacing.s16,
      children: [for (final alert in alerts) _row(context, alert, now)],
    );
  }

  Widget _row(BuildContext context, Alert alert, DateTime now) {
    final (kind, severity) = severityLabel(alert.severity);
    return AlertRow(
      kind: kind,
      title: alert.title,
      subtitle: Strings.alertSubtitle(
        severity,
        alert.serverName,
        formatElapsed(alert.openedAt, now),
      ),
      onTap: () => context.push(AppRoutes.alert(alert.id)),
    );
  }
}
