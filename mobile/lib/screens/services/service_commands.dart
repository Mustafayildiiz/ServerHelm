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

/// The agent sends the new state of a container about a second after the result of the
/// command (docs/03, Tam servis senkronu). The services are loaded once more after this.
const serviceStatusDelay = Duration(seconds: 2);

/// What has to be confirmed before [action] is sent to a service, or `null`.
({String title, String text, bool danger})? questionFor(
  CommandAction action,
  String service,
) => switch (action) {
  CommandAction.stop => (
    title: Strings.stopTitle(service),
    text: Strings.stopText,
    danger: true,
  ),
  CommandAction.restart => (
    title: Strings.restartTitle(service),
    text: Strings.restartText,
    danger: false,
  ),
  _ => null,
};

/// What to say when the backend has refused [action].
String deniedText(CommandAction action, String service) => switch (action) {
  CommandAction.start => Strings.deniedStart(service),
  CommandAction.stop => Strings.deniedStop(service),
  CommandAction.restart => Strings.deniedRestart(service),
  _ => Strings.deniedLog(service),
};

/// How [command] has ended.
String outcomeText(Command command, String service) {
  final done = command.status == CommandStatus.succeeded;
  final message = switch (command.result?.message) {
    final text? when text.isNotEmpty => text,
    _ => commandStatusLabel(command.status),
  };
  return switch (command.action) {
    CommandAction.start when done => Strings.serviceStarted(service),
    CommandAction.stop when done => Strings.serviceStopped(service),
    CommandAction.restart when done => Strings.serviceRestarted(service),
    final action => Strings.commandNotDone(actionLabel(action), message),
  };
}

/// Sends [action] to [service] and says whether it was accepted. What the agent makes of
/// it comes later, see [CommandPoll].
///
/// [isOffline] says whether the agent is; without it `serverProvider` is asked.
/// [onReload] loads the service again after an answer that shows that it has changed.
Future<bool> sendCommand(
  BuildContext context,
  WidgetRef ref,
  Service service,
  CommandAction action, {
  bool? isOffline,
  required VoidCallback onReload,
  VoidCallback? onDenied,
}) async {
  final lane = (serviceId: service.id, isLog: action == CommandAction.logsTail);
  try {
    final notifier = ref.read(sendCommandProvider(lane).notifier);
    if (!await notifier.submit(action) || !context.mounted) return false;
    if (isOffline ??
        ref.read(serverProvider(service.serverId)).value?.health ==
            ServerHealth.offline) {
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
void showOutcome(BuildContext context, Service service, Command command) =>
    showGlassSnackbar(
      context,
      outcomeText(command, service.name),
      kind: command.status == CommandStatus.succeeded
          ? SnackbarKind.success
          : SnackbarKind.error,
    );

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
