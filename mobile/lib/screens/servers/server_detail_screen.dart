import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/form_notifier.dart';
import '../../providers/server_providers.dart';
import '../../services/api_exception.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'server_fields.dart';
import 'server_summary_card.dart';

/// 6. One server: its state, the ways to its details, and its management.
class ServerDetailScreen extends ConsumerStatefulWidget {
  const ServerDetailScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerDetailScreen> createState() => _ServerDetailScreenState();
}

/// Entries of the "more" menu.
enum _Manage { edit, revoke, delete }

class _ServerDetailScreenState extends ConsumerState<ServerDetailScreen> {
  /// Interval while the agent connects for the first time (docs/17, 5).
  static const _connecting = Duration(seconds: 3);

  // Of the sheet and the dialog. They live here because those still show them while
  // they close.
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _typedName = TextEditingController();
  final _nameMatches = ValueNotifier(false);

  String get _id => widget.serverId;

  ServerValues get _values =>
      (name: _name.text.trim(), description: _description.text.trim());

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _typedName.dispose();
    _nameMatches.dispose();
    super.dispose();
  }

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

  // Management.

  Future<void> _openMenu(BuildContext anchor, Server server) async {
    final choice = await showGlassContextMenu<_Manage>(
      anchor,
      items: [
        const GlassMenuItem(
          value: _Manage.edit,
          icon: AppIcons.pencil,
          label: Strings.editServer,
        ),
        if (server.agentPaired)
          const GlassMenuItem(
            value: _Manage.revoke,
            icon: AppIcons.key,
            label: Strings.revokeAgent,
          ),
        const GlassMenuItem(
          value: _Manage.delete,
          icon: AppIcons.trash,
          label: Strings.deleteServer,
          danger: true,
        ),
      ],
    );
    if (mounted) await _manage(choice, server);
  }

  Future<void> _manage(_Manage? choice, Server server) async =>
      switch (choice) {
        _Manage.edit => _edit(server),
        _Manage.revoke => _revoke(),
        _Manage.delete => _delete(server),
        null => null,
      };

  Future<void> _edit(Server server) async {
    _name.text = server.name;
    _description.text = server.description ?? '';
    final before = _values;
    // The dialogs open on the page, after the sheet has closed.
    final next = await showGlassSheet<_Manage>(
      context,
      title: Strings.editServer,
      hasUnsavedChanges: () => _values != before,
      content: (sheet) => Consumer(
        builder: (_, ref, _) => ServerFormFields(
          form: ref.watch(editServerProvider(_id)),
          name: _name,
          description: _description,
          onChanged: (field) =>
              ref.read(editServerProvider(_id).notifier).change(_values, field),
          onSubmitted: () => _save(sheet),
        ),
      ),
      actions: (sheet) => [
        _SheetButton(
          serverId: _id,
          builder: (form) => SubmitButton(
            label: Strings.save,
            busy: form.busy,
            wait: form.wait,
            onPressed: () => _save(sheet),
          ),
        ),
        if (server.agentPaired)
          _SheetButton(
            serverId: _id,
            builder: (form) => AppButton.secondary(
              label: Strings.revokeAgent,
              onPressed: form.busy
                  ? null
                  : () => Navigator.of(sheet).pop(_Manage.revoke),
            ),
          ),
        _SheetButton(
          serverId: _id,
          builder: (form) => AppButton.danger(
            label: Strings.deleteServer,
            onPressed: form.busy
                ? null
                : () => Navigator.of(sheet).pop(_Manage.delete),
          ),
        ),
      ],
    );
    if (mounted) await _manage(next, server);
  }

  Future<void> _save(BuildContext sheet) async {
    final notifier = ref.read(editServerProvider(_id).notifier);
    try {
      if (!await notifier.submit(_values)) return;
      if (sheet.mounted) Navigator.of(sheet).pop();
      if (!mounted) return;
      showGlassSnackbar(context, Strings.serverUpdated);
      _reload();
    } on ApiException catch (error) {
      // The permission or the server is gone. The sheet would cover the message.
      if (sheet.mounted) Navigator.of(sheet).pop();
      if (mounted) showApiError(context, error, reload: _reload);
    }
  }

  Future<void> _revoke() async {
    final confirmed = await showGlassDialog(
      context,
      title: Strings.revokeTitle,
      message: Strings.revokeText,
      confirmLabel: Strings.revoke,
      danger: true,
    );
    if (confirmed && mounted && await _send(ServerAction.revokeAgent)) {
      if (!mounted) return;
      showGlassSnackbar(context, Strings.agentRevoked);
      _reload();
    }
  }

  Future<void> _delete(Server server) async {
    _typedName.clear();
    _nameMatches.value = false;
    final confirmed = await showGlassDialog(
      context,
      title: Strings.deleteServerTitle(server.name),
      message: Strings.deleteServerText,
      confirmLabel: Strings.delete,
      danger: true,
      confirmEnabled: _nameMatches,
      content: AppTextField(
        label: Strings.serverName,
        controller: _typedName,
        autofocus: true,
        textInputAction: TextInputAction.done,
        // Keyboards like to add a space.
        onChanged: (text) => _nameMatches.value = text.trim() == server.name,
      ),
    );
    if (confirmed && mounted && await _send(ServerAction.delete)) {
      if (!mounted) return;
      showGlassSnackbar(context, Strings.serverDeleted);
      leaveFor(context, AppRoutes.servers);
    }
  }

  Future<bool> _send(ServerAction action) => showFormResult(
    context,
    ref.read(serverActionProvider(_id).notifier).submit(action),
    reload: _reload,
  );

  // Page.

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(serverProvider(_id));
    // Alive as long as the screen, because a request may run.
    ref.watch(serverActionProvider(_id));
    final server = value.value;
    final managed = server != null && server.can(Capability.serverManage);

    return AppPage(
      topBar: GlassTopBar.detail(
        title: server?.name ?? Strings.titleServer,
        onBack: () => goBack(context, fallback: AppRoutes.servers),
        onMore: managed ? (anchor) => _openMenu(anchor, server) : null,
      ),
      builder: (context, padding) => Countdown(
        wait: server?.health == ServerHealth.pending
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
            builder: (context, server) => AppPageColumns(
              padding: padding,
              leading: _state(server, isConnecting: connecting != null),
              trailing: [..._monitoring(server), ..._management(server)],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _state(Server server, {required bool isConnecting}) {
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
      ServerSummaryCard(server: server, onTap: pairs ? pair : null),
      if (about.isNotEmpty) _Footnote(about.join('\n')),
      if (pairs)
        InfoBanner(
          kind: BannerKind.info,
          title: Strings.pairingUnfinished,
          action: AppButton(label: Strings.pair, onPressed: pair),
        ),
      if (server.health == ServerHealth.offline) ...[
        ..._queue(),
        const _Footnote(Strings.offlineText),
      ],
    ];
  }

  /// What waits for the agent. Left out while it is unknown.
  List<Widget> _queue() {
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
          SettingRow(
            icon: icon,
            label: label,
            value: value,
            onTap: () => context.push(route),
          ),
    ];
    return [
      if (rows.isNotEmpty) ...[
        const SectionHeader(Strings.monitoring),
        ListGroup(children: rows),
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
            onTap: () => _edit(server),
          ),
          SettingRow(
            icon: AppIcons.trash,
            label: Strings.deleteServer,
            danger: true,
            onTap: () => _delete(server),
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

/// A button of the sheet that follows the state of its form.
class _SheetButton extends ConsumerWidget {
  const _SheetButton({required this.serverId, required this.builder});

  final String serverId;
  final Widget Function(FormStatus form) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(ref.watch(editServerProvider(serverId)));
}
