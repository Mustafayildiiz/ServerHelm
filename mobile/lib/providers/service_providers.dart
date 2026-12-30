import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/idempotency_key.dart';
import '../core/wait.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import 'app_providers.dart';
import 'form_notifier.dart';
import 'server_providers.dart';

/// The services of a server whose name contains `query`, see [allServices].
final servicesProvider = FutureProvider.autoDispose
    .family<List<Service>, ({String serverId, String query})>(
      (ref, key) => ref
          .watch(repositoriesProvider)
          .services
          .services(
            key.serverId,
            query: key.query == allServices ? null : key.query,
          ),
    );

const allServices = '';

final serviceProvider = FutureProvider.autoDispose.family<Service, String>(
  (ref, id) => ref.watch(repositoriesProvider).services.service(id),
);

/// The last commands of a service. Only for users with `command.history`; the backend
/// would give others their own commands.
final commandHistoryProvider = FutureProvider.autoDispose
    .family<List<Command>, ({String serverId, String serviceId})>((
      ref,
      key,
    ) async {
      final page = await ref
          .watch(repositoriesProvider)
          .services
          .commands(key.serverId, serviceId: key.serviceId, limit: 20);
      return page.items;
    });

/// The last three commands of a server that are not about logs, for screen 3. The backend
/// leaves out those of others when the user may not see them.
final recentCommandsProvider = FutureProvider.autoDispose
    .family<List<Command>, String>((ref, serverId) async {
      final page = await ref
          .watch(repositoriesProvider)
          .services
          .commands(serverId, limit: 20);
      return page.items
          .where((command) => command.action != CommandAction.logsTail)
          .take(3)
          .toList();
    });

/// Which commands of a service are followed. Logs are on their own, because they run
/// next to the other commands (docs/moduller/komut-kuyrugu.md).
typedef CommandLane = ({String serviceId, bool isLog});

/// The command of a lane that has not ended yet.
@immutable
class FollowedCommand {
  const FollowedCommand({this.command, this.ended = const {}});

  /// Newest known state of the command that was sent or asked for last.
  final ActiveCommand? command;

  /// Commands that have ended here. A service that was loaded before still names them.
  final Set<String> ended;

  /// What keeps the buttons of [service] closed.
  ActiveCommand? activeOf(Service service) =>
      command ??
      switch (service.activeCommand) {
        final active? when !ended.contains(active.id) => active,
        _ => null,
      };
}

final followedCommandProvider = NotifierProvider.autoDispose
    .family<CommandFollower, FollowedCommand, CommandLane>(
      (_) => CommandFollower(),
    );

class CommandFollower extends Notifier<FollowedCommand> {
  final _reported = <String>{};
  final _unreadable = <String>{};
  Wait? _wait;

  @override
  FollowedCommand build() => const FollowedCommand();

  void follow(Command command) {
    final known = state.command;
    // Most answers bring nothing new. The screen is not drawn again for them.
    if (known?.id == command.id && known?.status == command.status) return;
    state = FollowedCommand(
      command: ActiveCommand(
        id: command.id,
        action: command.action,
        status: command.status,
      ),
      ended: state.ended,
    );
  }

  /// Asks once for the command [id]. Returns it when it has ended, and only the first
  /// time. An error is not shown: the next call may work.
  Future<Command?> poll(String id) async {
    final now = ref.read(clockProvider)();
    if (!(_wait?.isOver(now) ?? true)) return null;
    final Command command;
    try {
      command = await ref.read(repositoriesProvider).services.command(id);
    } on ApiException catch (error) {
      if (!ref.mounted) return null;
      if (error.code == ApiErrorCode.notFound) _unreadable.add(id);
      if (error.retryAfter case final time?) {
        _wait = Wait(ref.read(clockProvider)(), time);
      }
      return null;
    }
    if (!ref.mounted || state.ended.contains(id)) return null;
    if (!command.status.isFinal) {
      follow(command);
      return null;
    }
    if (!_reported.add(id)) return null;
    _reloadLists(ref, command);
    return command;
  }

  /// Whether the backend does not show the command. That is so for the command of
  /// someone else without `command.history`.
  bool isUnreadable(String id) => _unreadable.contains(id);

  /// Opens the buttons after the command [id].
  void end(String id) {
    if (!ref.mounted) return;
    state = FollowedCommand(
      command: state.command?.id == id ? null : state.command,
      ended: {...state.ended, id},
    );
  }
}

/// Loads the lists again that show [command].
void _reloadLists(Ref ref, Command command) {
  ref.invalidate(queuedCommandsProvider(command.serverId));
  ref.invalidate(recentCommandsProvider(command.serverId));
  ref.invalidate(
    commandHistoryProvider((
      serverId: command.serverId,
      serviceId: command.serviceId,
    )),
  );
}

/// Sends the commands of a lane and follows them.
final sendCommandProvider = NotifierProvider.autoDispose
    .family<CommandSender, FormStatus, CommandLane>(CommandSender.new);

class CommandSender extends FormNotifier<CommandAction> {
  CommandSender(this._lane);

  final CommandLane _lane;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(CommandAction action) async {
    final services = ref.read(repositoriesProvider).services;
    final follower = ref.read(followedCommandProvider(_lane).notifier);
    // One key per tap, also when the request has to be repeated.
    final key = newIdempotencyKey();
    Future<Command> request() => action == CommandAction.logsTail
        ? services.requestLogs(_lane.serviceId, idempotencyKey: key)
        : services.run(_lane.serviceId, action, idempotencyKey: key);

    Command command;
    try {
      command = await request();
    } on ApiException catch (error) {
      if (error.code != ApiErrorCode.network) rethrow;
      // It may have arrived without an answer.
      command = await request();
    }
    if (!ref.mounted) return;
    follower.follow(command);
    _reloadLists(ref, command);
  }

  /// Only the log button has room for a countdown.
  @override
  void startWait(Duration time) {
    if (_lane.isLog) super.startWait(time);
  }

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

/// Which start of the current group is running: the [index]th of [total].
typedef GroupStartProgress = ({int index, int total});

/// Starts the services of a group one after the other (docs/17, 8). Leaving the screen
/// disposes it, and the rest is not sent.
final groupStartProvider = NotifierProvider.autoDispose
    .family<
      GroupStarter,
      GroupStartProgress?,
      ({String serverId, String group})
    >((_) => GroupStarter());

class GroupStarter extends Notifier<GroupStartProgress?> {
  /// docs/moduller/komut-kuyrugu.md
  static const _interval = Duration(seconds: 2);

  /// Longer than the backend lets a command live, so only a lost connection ends here.
  static const _maxPolls = 200;

  @override
  GroupStartProgress? build() => null;

  /// How many of [services] have started. `null` when a start is running already or the
  /// screen was left.
  Future<int?> start(List<Service> services) async {
    if (state != null) return null;
    var started = 0;
    for (final (index, service) in services.indexed) {
      state = (index: index + 1, total: services.length);
      if (await _startOne(service.id)) started++;
      if (!ref.mounted) return null;
    }
    state = null;
    return started;
  }

  Future<bool> _startOne(String serviceId) async {
    final repository = ref.read(repositoriesProvider).services;
    final key = newIdempotencyKey();
    Future<Command> request() =>
        repository.run(serviceId, CommandAction.start, idempotencyKey: key);
    try {
      Command command;
      try {
        command = await request();
      } on ApiException catch (error) {
        if (error.code != ApiErrorCode.network) rethrow;
        command = await request();
      }
      for (var poll = 0; !command.status.isFinal && poll < _maxPolls; poll++) {
        await Future<void>.delayed(_interval);
        if (!ref.mounted) return false;
        try {
          command = await repository.command(command.id);
        } on ApiException catch (error) {
          if (error.code != ApiErrorCode.network) rethrow;
        }
      }
      return command.status == CommandStatus.succeeded;
    } on ApiException {
      return false;
    }
  }
}
