import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/routes.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../models/models.dart';
import '../providers/app_providers.dart';
import '../providers/server_providers.dart';
import '../widgets/widgets.dart';
import 'alerts/alert_parts.dart';
import 'root_top_bar.dart';
import 'servers/server_management.dart';
import 'servers/server_summary_card.dart';

/// 3. The servers as cards that are swiped sideways, and the open alerts.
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
    final landscape = AppPage.hasHeaderRow(context);
    final oneColumn = !landscape || alertSection.isEmpty;
    return AppPageColumns(
      padding: padding,
      leading: [
        CardCarousel(
          key: const ValueKey('servers'),
          sideBySide: landscape && oneColumn ? 2 : 1,
          // Up to the edges of the screen, but not below the menu at the side.
          bleed: EdgeInsets.only(
            left: landscape ? 0 : padding.left,
            right: oneColumn ? padding.right : 0,
          ),
          cards: [
            for (final server in servers)
              ServerSummaryCard(
                key: ValueKey(server.id),
                server: server,
                isOverview: true,
                onTap: () => context.push(AppRoutes.server(server.id)),
                onEdit: () => editServer(server),
              ),
          ],
        ),
      ],
      trailing: alertSection,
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
      spacing: AppSpacing.s8,
      children: [
        for (final alert in alerts)
          AlertTile(
            key: ValueKey(alert.id),
            alert: alert,
            now: now,
            onTap: () => context.push(AppRoutes.alert(alert.id)),
          ),
      ],
    );
  }
}
