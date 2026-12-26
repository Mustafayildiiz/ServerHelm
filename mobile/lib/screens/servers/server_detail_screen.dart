import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'server_management.dart';
import 'server_summary_card.dart';

/// 6. One server: its state, the ways to its details, and its management.
class ServerDetailScreen extends ConsumerStatefulWidget {
  const ServerDetailScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerDetailScreen> createState() => _ServerDetailScreenState();
}

class _ServerDetailScreenState extends ConsumerState<ServerDetailScreen>
    with ServerManagement<ServerDetailScreen> {
  /// Interval while the agent connects for the first time (docs/17, 5).
  static const _connecting = Duration(seconds: 3);

  String get _id => widget.serverId;

  Future<void> _refresh() async {
    // A server that is being deleted would answer with 404.
    if (ref.read(serverActionProvider(_id)).busy) return;
    final server = ref.read(serverProvider(_id)).value;
    await Future.wait([
      ref.refresh(serverProvider(_id).future),
      if (server?.health == ServerHealth.offline)
        ref.refresh(queuedCommandsProvider(_id).future),
    ]);
  }

  /// For changes on this screen. An error is left to `DataView`.
  void _reload() => ref.invalidate(serverProvider(_id));

  @override
  void onServerDeleted() => leaveFor(context, AppRoutes.servers);

  Future<void> _openMenu(BuildContext anchor, Server server) async {
    final choice = await showGlassContextMenu<ServerTask>(
      anchor,
      items: [
        const GlassMenuItem(
          value: ServerTask.edit,
          icon: AppIcons.pencil,
          label: Strings.editServer,
        ),
        if (server.agentPaired)
          const GlassMenuItem(
            value: ServerTask.revoke,
            icon: AppIcons.key,
            label: Strings.revokeAgent,
          ),
        const GlassMenuItem(
          value: ServerTask.delete,
          icon: AppIcons.trash,
          label: Strings.deleteServer,
          danger: true,
        ),
      ],
    );
    if (mounted) await manage(choice, server);
  }

  // Page.

  @override
  Widget build(BuildContext context) {
    final provider = serverProvider(_id);
    // Alive as long as the screen, see [_refresh].
    ref.listen(serverActionProvider(_id), (_, _) {});
    final (name, managed) = ref.watch(
      provider.select(
        (server) => (
          server.value?.name,
          server.value?.can(Capability.serverManage) ?? false,
        ),
      ),
    );
    return AppPage(
      topBar: GlassTopBar.detail(
        title: name ?? Strings.titleServer,
        onBack: () => goBack(context, fallback: AppRoutes.servers),
        onMore: managed
            ? (anchor) => _openMenu(anchor, ref.read(provider).requireValue)
            : null,
      ),
      builder: (context, padding) => Consumer(
        builder: (context, ref, _) {
          final value = ref.watch(provider);
          return Countdown(
            wait: value.value?.health == ServerHealth.pending
                ? ref.watch(agentWaitProvider(_id))
                : null,
            builder: (context, connecting) => AutoRefresh(
              every: connecting == null ? AutoRefresh.usual : _connecting,
              edgeOffset: padding.top,
              onRefresh: _refresh,
              child: DataView(
                value: value,
                errorTitle: Strings.serverFailed,
                onRetry: _reload,
                frame: (state) =>
                    AppPageColumns(padding: padding, leading: [state]),
                builder: (context, server) {
                  final state = _state(
                    ref,
                    server,
                    isConnecting: connecting != null,
                  );
                  final management = _management(server);
                  final landscape = AppPage.hasHeaderRow(context);
                  return AppPageColumns(
                    padding: padding,
                    leading: [...state, if (landscape) ...management],
                    trailing: [
                      ..._monitoring(server),
                      if (!landscape) ...management,
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _state(
    WidgetRef ref,
    Server server, {
    required bool isConnecting,
  }) {
    final pairs =
        server.health == ServerHealth.pending &&
        !server.agentPaired &&
        !isConnecting &&
        server.can(Capability.serverManage);
    void pair() => context.push(AppRoutes.pairServer(_id));

    final agent = [
      ?server.osInfo,
      if (server.agentVersion case final version?) Strings.agentInfo(version),
    ].join(' · ');
    final about = [?server.description, if (agent.isNotEmpty) agent];
    return [
      ServerSummaryCard(
        server: server,
        onTap: pairs ? pair : null,
        onEdit: () => editServer(server),
      ),
      if (about.isNotEmpty) _Footnote(about.join('\n')),
      if (pairs)
        InfoBanner(
          kind: BannerKind.info,
          title: Strings.pairingUnfinished,
          action: AppButton(label: Strings.pair, onPressed: pair),
        ),
      if (server.health == ServerHealth.offline) ...[
        ..._queue(ref),
        const _Footnote(Strings.offlineText),
      ],
    ];
  }

  /// What waits for the agent. Left out while it is unknown.
  List<Widget> _queue(WidgetRef ref) {
    final commands = ref.watch(queuedCommandsProvider(_id)).value ?? const [];
    if (commands.isEmpty) return const [];
    return [
      InfoBanner(
        kind: BannerKind.warning,
        title: Strings.queuedCount(commands.length),
        message: Strings.queuedText,
      ),
      const SectionHeader(Strings.queuedCommands),
      ListGroup(
        children: [
          for (final command in commands)
            SettingRow(
              icon: AppIcons.clock,
              label: Strings.queuedCommand(
                command.serviceName,
                actionLabel(command.action),
              ),
              value: Strings.commandQueued,
            ),
        ],
      ),
    ];
  }

  List<Widget> _monitoring(Server server) {
    final rows = [
      for (final (capability, icon, label, value, route) in [
        (
          Capability.serverView,
          AppIcons.chartLine,
          Strings.titleMetrics,
          Strings.metricsValue,
          AppRoutes.metrics(_id),
        ),
        (
          Capability.serviceView,
          AppIcons.hardDrives,
          Strings.titleServices,
          '${server.serviceCount}',
          AppRoutes.services(_id),
        ),
        (
          Capability.serviceView,
          AppIcons.terminal,
          Strings.titleConsole,
          Strings.consoleValue,
          AppRoutes.console(_id),
        ),
        (
          Capability.memberManage,
          AppIcons.users,
          Strings.titleMembers,
          '${server.memberCount}',
          AppRoutes.members(_id),
        ),
        (
          Capability.reportView,
          AppIcons.fileText,
          Strings.titleReports,
          null,
          AppRoutes.reports(_id),
        ),
        (
          Capability.auditRead,
          AppIcons.shieldCheck,
          Strings.titleAudit,
          null,
          AppRoutes.audit(_id),
        ),
      ])
        if (server.can(capability))
          (icon: icon, label: label, value: value, route: route),
    ];
    return [
      if (rows.isNotEmpty) ...[
        const SectionHeader(Strings.monitoring),
        Keep(
          value: rows,
          builder: (context, rows) => ListGroup(
            children: [
              for (final row in rows)
                SettingRow(
                  icon: row.icon,
                  label: row.label,
                  value: row.value,
                  onTap: () => context.push(row.route),
                ),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _management(Server server) => [
    if (server.can(Capability.serverManage)) ...[
      const SectionHeader(Strings.management),
      ListGroup(
        children: [
          SettingRow(
            icon: AppIcons.pencil,
            label: Strings.editServer,
            onTap: () => editServer(server),
          ),
          SettingRow(
            icon: AppIcons.trash,
            label: Strings.deleteServer,
            danger: true,
            onTap: () => deleteServer(server),
          ),
        ],
      ),
    ],
  ];
}

class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppText.footnote.copyWith(color: context.colors.textSecondary),
  );
}
