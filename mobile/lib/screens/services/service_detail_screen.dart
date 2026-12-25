import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/server_providers.dart';
import '../../providers/service_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'service_card.dart';
import 'service_commands.dart';

/// What the service list wants the detail to do.
enum ServiceDetailRequest { fetchLog }

/// 9. One service: its state, its commands and its log.
///
/// It does not load itself again: a permission that was taken away shows with the next
/// tap (docs/05, Yenileme).
class ServiceDetailScreen extends ConsumerStatefulWidget {
  const ServiceDetailScreen({super.key, required this.serviceId, this.request});

  final String serviceId;
  final ServiceDetailRequest? request;

  @override
  ConsumerState<ServiceDetailScreen> createState() =>
      _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends ConsumerState<ServiceDetailScreen> {
  /// Kept here only, because a log may hold secrets. `null` until it was fetched.
  List<String>? _log;

  /// What the backend refused last.
  CommandAction? _denied;

  String get _id => widget.serviceId;
  CommandLane get _logLane => (serviceId: _id, isLog: true);

  @override
  void initState() {
    super.initState();
    if (widget.request == ServiceDetailRequest.fetchLog) {
      ref
          .read(serviceProvider(_id).future)
          .then((service) {
            if (mounted &&
                possibleActions(service).contains(CommandAction.logsTail)) {
              return _fetchLog(service);
            }
          })
          // `DataView` shows it.
          .ignore();
    }
  }

  Future<void> _refresh() async {
    final service = ref.read(serviceProvider(_id)).value;
    await Future.wait([
      ref.refresh(serviceProvider(_id).future),
      if (service != null) ...[
        ref.refresh(serverProvider(service.serverId).future),
        if (_seesHistory(service))
          ref.refresh(commandHistoryProvider(_history(service)).future),
      ],
    ]);
  }

  /// For changes on this screen. An error is left to `DataView`.
  void _reload() => _refresh().ignore();

  bool _seesHistory(Service service) =>
      ref
          .read(serverProvider(service.serverId))
          .value
          ?.can(Capability.commandHistory) ??
      false;

  static ({String serverId, String serviceId}) _history(Service service) =>
      (serverId: service.serverId, serviceId: service.id);

  Future<void> _fetchLog(Service service) async {
    final accepted = await sendCommand(
      context,
      ref,
      service,
      CommandAction.logsTail,
      onReload: _reload,
      onDenied: () => _setDenied(CommandAction.logsTail),
    );
    if (accepted && mounted) _setDenied(null);
  }

  void _setDenied(CommandAction? action) => setState(() => _denied = action);

  Future<void> _logEnded(Service service, Command command) async {
    if (command.status != CommandStatus.succeeded) {
      showOutcome(context, service, command);
      return;
    }
    final output = command.result?.output;
    setState(
      () => _log = const LineSplitter().convert((output ?? '').trimRight()),
    );
    // Without `logs.read` the backend leaves it out.
    if (output == null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final provider = serviceProvider(_id);
    // Alive as long as the screen: the log may be requested before it is drawn.
    ref
      ..listen(sendCommandProvider(_logLane), (_, _) {})
      ..listen(followedCommandProvider(_logLane), (_, _) {});
    final (name, serverId) = ref.watch(
      provider.select(
        (service) => (service.value?.name, service.value?.serverId),
      ),
    );
    return AppPage(
      topBar: GlassTopBar.detail(
        title: name ?? Strings.titleService,
        onBack: () => goBack(
          context,
          fallback: serverId == null
              ? AppRoutes.servers
              : AppRoutes.services(serverId),
        ),
      ),
      builder: (context, padding) => AutoRefresh(
        onResume: false,
        edgeOffset: padding.top,
        onRefresh: _refresh,
        child: Consumer(
          builder: (context, ref, _) => DataView(
            value: ref.watch(provider),
            errorTitle: Strings.serviceFailed,
            onRetry: () => ref.invalidate(provider),
            frame: (state) =>
                AppPageColumns(padding: padding, leading: [state]),
            builder: (context, service) {
              final landscape = AppPage.hasHeaderRow(context);
              final history = _historySection(ref, service);
              return AppPageColumns(
                padding: padding,
                leading: [..._state(ref, service), if (landscape) ...history],
                trailing: [
                  if (possibleActions(service).contains(CommandAction.logsTail))
                    _logSection(service),
                  if (!landscape) ...history,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _state(WidgetRef ref, Service service) {
    final isRequested = ref.watch(
      sendCommandProvider(_logLane).select((form) => form.busy),
    );
    final isFetching =
        ref.watch(
          followedCommandProvider(_logLane)
              .select((followed) => followed.command != null),
        ) ||
        isRequested;
    return [
      ServiceCard(
        service: service,
        onReload: _refresh,
        onLog: isFetching ? null : () => _fetchLog(service),
        onAccepted: () => _setDenied(null),
        onDenied: _setDenied,
      ),
      if (_denied case final action?)
        InfoBanner(
          kind: BannerKind.error,
          title: Strings.deniedTitle,
          message: switch (action) {
            CommandAction.start => Strings.deniedStart(service.name),
            CommandAction.stop => Strings.deniedStop(service.name),
            CommandAction.restart => Strings.deniedRestart(service.name),
            _ => Strings.deniedLog(service.name),
          },
        ),
      if (service.status == ServiceStatus.missing)
        const InfoBanner(
          kind: BannerKind.info,
          title: Strings.serviceGone,
          message: Strings.serviceGoneText,
        )
      else if (!_controls.any(service.can) && !service.can(Capability.logsRead))
        const InfoBanner(
          kind: BannerKind.info,
          title: Strings.statusOnly,
          message: Strings.statusOnlyText,
        ),
    ];
  }

  static const _controls = [
    Capability.serviceStart,
    Capability.serviceStop,
    Capability.serviceRestart,
  ];

  /// The title, the lines and the button. In landscape the button is next to the title.
  Widget _logSection(Service service) => Consumer(
    builder: (context, ref, _) {
      final form = ref.watch(sendCommandProvider(_logLane));
      final command = ref.watch(followedCommandProvider(_logLane)).command;
      final log = _log;
      final inTitle = log != null && AppPage.hasHeaderRow(context);
      final button = SubmitButton(
        label: command != null
            ? Strings.fetchingLog
            : log == null
            ? Strings.fetchLog
            : Strings.refreshLog,
        variant: AppButtonVariant.secondary,
        expand: !inTitle,
        busy: form.busy,
        wait: form.wait,
        onPressed: command == null ? () => _fetchLog(service) : null,
      );
      return CommandPoll(
        lane: _logLane,
        commandId: command?.id,
        onEnded: (command) => _logEnded(service, command),
        // The user is no member any more. The service says so too.
        onUnreadable: () async => _reload(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: inTitle ? AppSpacing.s12 : AppSpacing.s16,
          children: [
            if (log != null)
              SectionHeader(
                Strings.logTitle(log.length),
                trailing: inTitle ? button : null,
              ),
            if (log != null && log.isEmpty)
              const _Note(Strings.logEmpty)
            else if (log != null)
              LogBox(lines: log),
            if (!inTitle) button,
          ],
        ),
      );
    },
  );

  List<Widget> _historySection(WidgetRef ref, Service service) {
    final seesHistory = ref.watch(
      serverProvider(service.serverId)
          .select((server) => server.value?.can(Capability.commandHistory)),
    );
    if (seesHistory == null) return const [];
    if (!seesHistory) {
      return [
        if (_controls.any(service.can)) const _Note(Strings.historyHidden),
      ];
    }
    return [
      const SectionHeader(Strings.commandHistory),
      _History(commandHistoryProvider(_history(service))),
    ];
  }
}

class _History extends ConsumerWidget {
  const _History(this.provider);

  final FutureProvider<List<Command>> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    return DataView(
      value: ref.watch(provider),
      errorTitle: Strings.historyFailed,
      onRetry: () => ref.invalidate(provider),
      builder: (context, commands) => commands.isEmpty
          ? const FeedbackState.empty(
              icon: AppIcons.clock,
              title: Strings.historyEmpty,
            )
          : Keep(
              value: [
                for (final command in commands)
                  (
                    name: command.requestedBy.displayName,
                    action: command.action,
                    time: formatElapsed(command.createdAt, now),
                    status: command.status,
                  ),
              ],
              builder: (_, rows) => ListGroup(
                children: [
                  for (final row in rows)
                    AuditRow(
                      actorName: row.name,
                      sentence: Strings.commandGiven(
                        row.name,
                        actionLabel(row.action),
                      ),
                      detail: row.time,
                      badge: commandBadge(row.status),
                    ),
                ],
              ),
            ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppText.footnote.copyWith(color: context.colors.textSecondary),
  );
}
