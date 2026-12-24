import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/service_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'service_commands.dart';

/// `Row/Service` with working buttons, for screens 8 and 9.
///
/// The screen has to watch `serverProvider` of the server: an agent that is offline
/// changes the message after sending.
class ServiceCard extends ConsumerStatefulWidget {
  const ServiceCard({
    super.key,
    required this.service,
    required this.onReload,
    required this.onLog,
    this.onAccepted,
    this.onDenied,
    this.onTap,
  });

  final Service service;

  /// Loads the service again. It may fail, the screen shows that.
  final Future<void> Function() onReload;

  /// `null` closes the log button.
  final VoidCallback? onLog;

  /// A command was accepted, or refused with a 403.
  final VoidCallback? onAccepted;
  final ValueChanged<CommandAction>? onDenied;

  /// Opens the detail. A card with it is in a list, where the state of a command takes
  /// the place of the badge.
  final VoidCallback? onTap;

  @override
  ConsumerState<ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends ConsumerState<ServiceCard> {
  /// The agent sends the new state of a container about a second after the result of the
  /// command (docs/03, Tam servis senkronu).
  static const _statusDelay = Duration(seconds: 2);

  Timer? _lateReload;

  CommandLane get _lane => (serviceId: widget.service.id, isLog: false);

  @override
  void dispose() {
    _lateReload?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      await widget.onReload();
    } on Exception {
      // Left to the `DataView` of the screen.
    }
  }

  Future<void> _send(CommandAction action) async {
    final name = widget.service.name;
    final question = switch (action) {
      CommandAction.stop => (
        title: Strings.stopTitle(name),
        text: Strings.stopText,
        danger: true,
      ),
      CommandAction.restart => (
        title: Strings.restartTitle(name),
        text: Strings.restartText,
        danger: false,
      ),
      _ => null,
    };
    if (question != null) {
      final confirmed = await showGlassDialog(
        context,
        title: question.title,
        message: question.text,
        confirmLabel: actionLabel(action),
        danger: question.danger,
      );
      if (!confirmed || !mounted) return;
    }
    final accepted = await sendCommand(
      context,
      ref,
      widget.service,
      action,
      onReload: _reload,
      onDenied: () => widget.onDenied?.call(action),
    );
    if (accepted && mounted) widget.onAccepted?.call();
  }

  Future<void> _ended(Command command) async {
    showOutcome(context, widget.service, command);
    await _reload();
    if (mounted) _lateReload = Timer(_statusDelay, _reload);
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final followed = ref.watch(followedCommandProvider(_lane));
    final active = followed.activeOf(service);
    final isClosed =
        active != null || ref.watch(sendCommandProvider(_lane)).busy;
    final inList = widget.onTap != null;

    VoidCallback? send(CommandAction action) =>
        isClosed ? null : () => _send(action);
    final memory = service.memLimitBytes;
    return CommandPoll(
      lane: _lane,
      // A list loads itself again and again. It only follows what was sent here.
      commandId: inList ? followed.command?.id : active?.id,
      onEnded: _ended,
      onUnreadable: _reload,
      child: ServiceRow(
        name: service.name,
        detail: Strings.serviceDetail(
          service.image,
          memory == null ? null : formatMemory(memory),
        ),
        badge: active != null && inList
            ? commandBadge(active.status)
            : serviceBadge(service.status),
        statusText: active == null || inList
            ? null
            : Strings.inProgress(commandStatusLabel(active.status)),
        actions: [
          for (final action in possibleActions(service))
            switch (action) {
              CommandAction.start => ServiceAction.start(
                onPressed: send(action),
              ),
              CommandAction.stop => ServiceAction.stop(onPressed: send(action)),
              CommandAction.restart => ServiceAction.restart(
                onPressed: send(action),
              ),
              _ => ServiceAction.log(onPressed: isClosed ? null : widget.onLog),
            },
        ],
        onTap: widget.onTap,
      ),
    );
  }
}
