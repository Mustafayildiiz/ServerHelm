import 'dart:async';

import 'package:flutter/foundation.dart';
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

class _ServiceCardState extends ConsumerState<ServiceCard>
    with AutomaticKeepAliveClientMixin {
  /// The agent sends the new state of a container about a second after the result of the
  /// command (docs/03, Tam servis senkronu).
  static const _statusDelay = Duration(seconds: 2);

  Timer? _lateReload;

  CommandLane get _lane => (serviceId: widget.service.id, isLog: false);

  /// A list drops cards that are far away. One that waits for the result of its command
  /// has to stay, because it tells the user how it ended.
  @override
  bool get wantKeepAlive =>
      widget.onTap != null &&
      (ref.read(followedCommandProvider(_lane)).command != null ||
          ref.read(sendCommandProvider(_lane)).busy ||
          (_lateReload?.isActive ?? false));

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
    super.build(context);
    final service = widget.service;
    final followed = ref.watch(followedCommandProvider(_lane));
    final active = followed.activeOf(service);
    final isClosed =
        active != null || ref.watch(sendCommandProvider(_lane)).busy;
    final inList = widget.onTap != null;

    final memory = service.memLimitBytes;
    return CommandPoll(
      lane: _lane,
      // A list loads itself again and again. It only follows what was sent here.
      commandId: inList ? followed.command?.id : active?.id,
      onEnded: _ended,
      onUnreadable: _reload,
      child: Keep(
        value: (
          name: service.name,
          detail: Strings.serviceDetail(
            service.image,
            memory == null ? null : formatMemory(memory),
          ),
          status: service.status,
          active: active?.status,
          actions: _Actions(possibleActions(service)),
          isClosed: isClosed,
          hasLog: widget.onLog != null,
          inList: inList,
        ),
        builder: (_, shown) => ServiceRow(
          name: shown.name,
          detail: shown.detail,
          badge: switch (shown.active) {
            final active? when shown.inList => commandBadge(active),
            _ => serviceBadge(shown.status),
          },
          statusText: switch (shown.active) {
            final active? when !shown.inList => Strings.inProgress(
              commandStatusLabel(active),
            ),
            _ => null,
          },
          // The callbacks use the newest widget, because this one is kept.
          actions: [
            for (final action in shown.actions.values)
              _button(action, isClosed: shown.isClosed, hasLog: shown.hasLog),
          ],
          onTap: shown.inList ? () => widget.onTap?.call() : null,
        ),
      ),
    );
  }

  ServiceAction _button(
    CommandAction action, {
    required bool isClosed,
    required bool hasLog,
  }) {
    final send = isClosed ? null : () => _send(action);
    return switch (action) {
      CommandAction.start => ServiceAction.start(onPressed: send),
      CommandAction.stop => ServiceAction.stop(onPressed: send),
      CommandAction.restart => ServiceAction.restart(onPressed: send),
      _ => ServiceAction.log(
        onPressed: isClosed || !hasLog ? null : () => widget.onLog?.call(),
      ),
    };
  }
}

/// A set with value equality.
@immutable
class _Actions {
  const _Actions(this.values);

  final Set<CommandAction> values;

  @override
  bool operator ==(Object other) =>
      other is _Actions && setEquals(values, other.values);

  @override
  int get hashCode => Object.hashAllUnordered(values);
}
