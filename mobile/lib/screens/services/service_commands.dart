import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/server_providers.dart';
import '../../providers/service_providers.dart';
import '../../services/api_exception.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// What the user can do with [service] now: the permissions that make sense in its state
/// (docs/17, 9).
Set<CommandAction> possibleActions(Service service) => {
  for (final action in switch (service.status) {
    ServiceStatus.running || ServiceStatus.unhealthy => const [
      CommandAction.restart,
      CommandAction.stop,
      CommandAction.logsTail,
    ],
    ServiceStatus.stopped => const [
      CommandAction.start,
      CommandAction.logsTail,
    ],
    ServiceStatus.restarting => const [
      CommandAction.stop,
      CommandAction.logsTail,
    ],
    ServiceStatus.missing || ServiceStatus.unknown => const <CommandAction>[],
  })
    if (_permissionOf(action) case final permission?
        when service.can(permission))
      action,
};

Capability? _permissionOf(CommandAction action) => switch (action) {
  CommandAction.start => Capability.serviceStart,
  CommandAction.stop => Capability.serviceStop,
  CommandAction.restart => Capability.serviceRestart,
  CommandAction.logsTail => Capability.logsRead,
  CommandAction.unknown => null,
};

/// Sends [action] to [service] and says whether it was accepted. What the agent makes of
/// it comes later, see [CommandPoll].
///
/// [onReload] loads the service again after an answer that shows that it has changed.
Future<bool> sendCommand(
  BuildContext context,
  WidgetRef ref,
  Service service,
  CommandAction action, {
  required VoidCallback onReload,
  VoidCallback? onDenied,
}) async {
  final lane = (serviceId: service.id, isLog: action == CommandAction.logsTail);
  try {
    final notifier = ref.read(sendCommandProvider(lane).notifier);
    if (!await notifier.submit(action) || !context.mounted) return false;
    final server = ref.read(serverProvider(service.serverId)).value;
    if (server?.health == ServerHealth.offline) {
      showGlassSnackbar(
        context,
        Strings.commandOffline,
        kind: SnackbarKind.info,
      );
    } else if (!lane.isLog) {
      showGlassSnackbar(context, Strings.commandAccepted);
    }
    return true;
  } on ApiException catch (error) {
    if (!context.mounted) return false;
    void show(String message) =>
        showGlassSnackbar(context, message, kind: SnackbarKind.error);
    switch (error.code) {
      case ApiErrorCode.notFound:
        leaveToList(context, AppRoutes.servers);
      case ApiErrorCode.forbidden:
        show(Strings.denied);
        onDenied?.call();
        onReload();
      case ApiErrorCode.commandInProgress ||
          ApiErrorCode.serviceMissing ||
          // Nobody knows whether it has arrived.
          ApiErrorCode.network:
        show(error.message);
        onReload();
      default:
        show(error.message);
    }
    return false;
  }
}

/// Tells how [command] on [service] has ended.
void showOutcome(BuildContext context, Service service, Command command) {
  final done = command.status == CommandStatus.succeeded;
  final message = switch (command.result?.message) {
    final text? when text.isNotEmpty => text,
    _ => commandStatusLabel(command.status),
  };
  showGlassSnackbar(context, switch (command.action) {
    CommandAction.start when done => Strings.serviceStarted(service.name),
    CommandAction.stop when done => Strings.serviceStopped(service.name),
    CommandAction.restart when done => Strings.serviceRestarted(service.name),
    final action => Strings.commandNotDone(actionLabel(action), message),
  }, kind: done ? SnackbarKind.success : SnackbarKind.error);
}

/// Asks for the state of a command until it has ended, but only while the page is
/// visible.
class CommandPoll extends ConsumerStatefulWidget {
  const CommandPoll({
    super.key,
    required this.lane,
    required this.commandId,
    required this.onEnded,
    this.onUnreadable,
    required this.child,
  });

  final CommandLane lane;

  /// `null` when there is nothing to wait for.
  final String? commandId;

  /// Shows the result and loads again what it has changed. The buttons stay closed until
  /// this is done.
  final Future<void> Function(Command command) onEnded;

  /// Called instead for a command that the user may not see.
  final Future<void> Function()? onUnreadable;
  final Widget child;

  @override
  ConsumerState<CommandPoll> createState() => _CommandPollState();
}

class _CommandPollState extends ConsumerState<CommandPoll> {
  /// docs/moduller/komut-kuyrugu.md
  static const _interval = Duration(seconds: 2);

  bool _isPolling = false;

  Future<void> _poll() async {
    final id = widget.commandId;
    if (id == null || _isPolling) return;
    _isPolling = true;
    final follower = ref.read(followedCommandProvider(widget.lane).notifier);
    try {
      final command = follower.isUnreadable(id)
          ? null
          : await follower.poll(id);
      if (command != null) {
        if (mounted) await widget.onEnded(command);
        follower.end(id);
      } else if (mounted && follower.isUnreadable(id)) {
        await widget.onUnreadable?.call();
      }
    } finally {
      _isPolling = false;
    }
  }

  @override
  Widget build(BuildContext context) => Repeat(
    every: widget.commandId == null ? null : _interval,
    onTick: _poll,
    child: widget.child,
  );
}
