import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/customization.dart';
import '../core/routes.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../models/models.dart';
import '../providers/customization_provider.dart';
import '../providers/server_providers.dart';
import '../providers/service_providers.dart';
import '../providers/update_provider.dart';
import '../widgets/widgets.dart';
import 'home_sections.dart';
import 'root_top_bar.dart';
import 'servers/server_management.dart';
import 'servers/server_summary_card.dart';
import 'update_row.dart';

/// 3. The open alerts, the servers as cards that are swiped sideways, and the services,
/// the last day and the last commands of the server that is shown.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with ServerManagement<HomeScreen> {
  static final _servers = serversProvider(allServers);

  /// A new point comes every 5 minutes (docs/05, Yenileme).
  static const _chartInterval = Duration(minutes: 5);

  /// A long word in the name of a server or service still fits next to its button.
  static const double _minColumn = 240;

  /// Id of the server whose card the row rests on, `null` before the first one is known.
  String? _shownId;

  /// Its place. Without that server, the one that took it is shown from then on, as in
  /// the row.
  int _shownIndex = 0;

  /// Counts the swipes to another card. Only the content of the page is built again.
  final _swipes = ValueNotifier(0);

  @override
  void dispose() {
    _swipes.dispose();
    super.dispose();
  }

  void _rest(Key? card) {
    final id = (card! as ValueKey<String>).value;
    if (id == _shownId) return;
    _shownId = id;
    _swipes.value++;
  }

  Server _shownOf(List<Server> servers) {
    final index = servers.indexWhere((server) => server.id == _shownId);
    _shownIndex = index >= 0
        ? index
        : math.min(_shownIndex, servers.length - 1);
    final shown = servers[_shownIndex];
    _shownId = shown.id;
    return shown;
  }

  static List<Server> _ordered(Customization custom, List<Server> servers) =>
      custom.ordered(servers, (server) => server.id);

  /// The shown server, if it has sections.
  Server? get _shown => switch (ref.read(_servers).value) {
    null || [] => null,
    final servers => switch (_shownOf(
      _ordered(ref.read(customizationProvider), servers),
    )) {
      Server(health: ServerHealth.pending) => null,
      final server => server,
    },
  };

  Future<void> _refresh() {
    ref.invalidate(unreadCountProvider);
    final shown = _shown;
    // What is hidden is not loaded.
    final sections = ref.read(customizationProvider).shownSections;
    return Future.wait([
      ref.refresh(_servers.future),
      ref.refresh(latestAlertsProvider.future),
      if (shown != null) ...[
        if (sections.contains(HomeSection.services) &&
            shown.can(Capability.serviceView))
          ref.refresh(
            servicesProvider((serverId: shown.id, query: allServices)).future,
          ),
        if (sections.contains(HomeSection.commands))
          ref.refresh(recentCommandsProvider(shown.id).future),
      ],
    ]);
  }

  void _refreshChart() {
    if (_shown case final shown?) {
      ref.invalidate(lastDayProvider(shown.id));
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: rootTopBar(context, ref, title: Strings.navHome),
    builder: (context, padding) => Repeat(
      every: _chartInterval,
      onTick: _refreshChart,
      child: AutoRefresh(
        every: AutoRefresh.usual,
        edgeOffset: padding.top,
        onRefresh: _refresh,
        onPull: _refreshChart,
        child: Consumer(
          builder: (context, ref, _) => DataView(
            value: ref.watch(_servers),
            errorTitle: Strings.serversFailed,
            onRetry: () => ref.invalidate(_servers),
            frame: (state) =>
                AppPageColumns(padding: padding, leading: [state]),
            builder: (context, servers) => ValueListenableBuilder(
              valueListenable: _swipes,
              builder: (context, _, _) => Consumer(
                builder: (context, ref, _) =>
                    _content(context, ref, padding, servers),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    EdgeInsets padding,
    List<Server> loaded,
  ) {
    final custom = ref.watch(customizationProvider);
    final servers = _ordered(custom, loaded);
    // Loaded together with the servers and not after them.
    final alerts = ref.watch(latestAlertsProvider);
    final updateRow = [
      if (ref.watch(updateProvider) case final version?)
        UpdateRow.overview(version, key: const ValueKey('update')),
    ];
    if (servers.isEmpty) {
      return AppPageColumns(
        padding: padding,
        leading: [...updateRow, _noServers(context)],
      );
    }
    final alertCount = servers.fold(
      0,
      (sum, server) => sum + server.openAlertCount,
    );
    final landscape = AppPage.hasHeaderRow(context);
    final sideBySide = AppPageColumns.areSideBySide(
      context,
      padding,
      minColumn: _minColumn,
    );
    final shown = _shownOf(servers);
    final hasSections = shown.health != ServerHealth.pending;

    final alertRow = [
      if (alertCount > 0 && (alerts.value?.isNotEmpty ?? true))
        DataView(
          key: const ValueKey('alerts'),
          value: alerts,
          list: null,
          errorTitle: Strings.alertsFailed,
          onRetry: () => ref.invalidate(latestAlertsProvider),
          builder: (_, alerts) => HomeAlerts(count: alertCount, alerts: alerts),
        ),
    ];
    final sections = hasSections ? custom.shownSections : const <HomeSection>[];
    // A section without content must not leave a gap.
    final chart = [
      if (sections.contains(HomeSection.chart) &&
          !(ref.watch(lastDayProvider(shown.id)).value?.points.isEmpty ??
              false))
        HomeChart(shown, key: ValueKey(('chart', shown.id))),
    ];
    final trailing = [
      if (sideBySide) ...[...updateRow, ...alertRow],
      if (shown.health == ServerHealth.offline)
        const InfoBanner(
          kind: BannerKind.warning,
          title: Strings.kindAgentOffline,
          message: Strings.agentOfflineText,
        ),
      for (final section in sections)
        ...switch (section) {
          HomeSection.services => [
            if (shown.can(Capability.serviceView))
              HomeServices(shown, key: ValueKey(('services', shown.id))),
          ],
          HomeSection.chart => sideBySide ? const <Widget>[] : chart,
          HomeSection.commands => [
            if (!(ref.watch(recentCommandsProvider(shown.id)).value?.isEmpty ??
                false))
              HomeCommands(shown, key: ValueKey(('commands', shown.id))),
          ],
        },
      if (hasSections && sections.isEmpty)
        Center(
          child: AppLink(
            label: Strings.editHome,
            onPressed: () => context.push(AppRoutes.homeSettings),
          ),
        ),
    ];
    // Next to the chart the cards stay in their column, whatever is in the other one.
    final twoColumns = sideBySide && (trailing.isNotEmpty || chart.isNotEmpty);
    return AppPageColumns(
      padding: padding,
      minColumn: _minColumn,
      leading: [
        if (!sideBySide) ...[...updateRow, ...alertRow],
        CardCarousel(
          key: const ValueKey('servers'),
          // Up to the edges of the screen, but not below the menu at the side.
          bleed: EdgeInsets.only(
            left: landscape ? 0 : padding.left,
            right: twoColumns ? 0 : padding.right,
          ),
          onRest: _rest,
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
        if (sideBySide) ...chart,
      ],
      trailing: twoColumns && trailing.isEmpty
          ? const [SizedBox.shrink()]
          : trailing,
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
