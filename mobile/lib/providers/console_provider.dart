import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/console_command.dart';
import '../core/strings.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import 'app_providers.dart';
import 'server_providers.dart';
import 'service_providers.dart';

/// One command of the console and what came of it.
@immutable
class ConsoleEntry {
  const ConsoleEntry({
    required this.id,
    required this.line,
    required this.time,
    required this.result,
  });

  final int id;

  /// As it was typed.
  final String line;
  final DateTime time;
  final ConsoleResult result;
}

sealed class ConsoleResult {
  const ConsoleResult();
}

/// `status` waits for its data.
class ConsoleLoading extends ConsoleResult {
  const ConsoleLoading();
}

class ConsoleOverview extends ConsoleResult {
  const ConsoleOverview(this.server, this.services);

  final Server server;
  final List<Service> services;
}

class ConsoleHelp extends ConsoleResult {
  const ConsoleHelp(this.verbs);

  final List<ConsoleVerb> verbs;
}

/// A command for a service has not ended yet.
class ConsoleWaiting extends ConsoleResult {
  const ConsoleWaiting(
    this.lane, {
    this.status = CommandStatus.queued,
    this.isOffline = false,
  });

  final CommandLane lane;
  final CommandStatus status;

  /// The agent was offline when the command was accepted.
  final bool isOffline;
}

/// How a command for a service has ended, except for a log that was read.
class ConsoleOutcome extends ConsoleResult {
  const ConsoleOutcome(this.command);

  final Command command;
}

class ConsoleLog extends ConsoleResult {
  const ConsoleLog(this.lines);

  final List<String> lines;
}

/// The backend has refused it with a 403.
class ConsoleDenied extends ConsoleResult {
  const ConsoleDenied(this.action, this.service);

  final CommandAction action;
  final String service;
}

class ConsoleProblem extends ConsoleResult {
  const ConsoleProblem(this.message);

  final String message;
}

/// A command that is sent only after the user has confirmed it.
typedef ConsoleQuestion = ({
  String line,
  CommandAction action,
  Service service,
});

@immutable
class ConsoleState {
  const ConsoleState({
    this.entries = const [],
    this.question,
    this.isChecking = false,
    this.lanes = const {},
  });

  /// Oldest first.
  final List<ConsoleEntry> entries;
  final ConsoleQuestion? question;

  /// The services are loaded again before a line is answered.
  final bool isChecking;

  /// Where commands were sent. They have to be polled, also after their entry was
  /// removed: otherwise the service would stay closed.
  final Set<CommandLane> lanes;

  ConsoleState _with({
    List<ConsoleEntry>? entries,
    bool? isChecking,
    Set<CommandLane>? lanes,
  }) => ConsoleState(
    entries: entries ?? this.entries,
    question: question,
    isChecking: isChecking ?? this.isChecking,
    lanes: lanes ?? this.lanes,
  );

  ConsoleState _asking(ConsoleQuestion? question) => ConsoleState(
    entries: entries,
    question: question,
    isChecking: isChecking,
    lanes: lanes,
  );
}

/// The console of a server. It lives as long as the screen and only in memory, because
/// a log may hold secrets.
final consoleProvider = NotifierProvider.autoDispose
    .family<ConsoleNotifier, ConsoleState, String>(ConsoleNotifier.new);

/// Runs the lines of the console. Commands are sent and followed by the same notifiers
/// as on screen 9.
///
/// Nothing is watched here: a rebuild would remove the output.
class ConsoleNotifier extends Notifier<ConsoleState> {
  ConsoleNotifier(this._serverId);

  static const _maxEntries = 50;

  final String _serverId;
  int _lastId = 0;

  /// Services whose status is older than the end of their last command.
  final _outdated = <String>{};

  /// Logs that were asked for and have not come yet.
  final _openLogs = <CommandLane>{};

  /// What the backend said last when it wanted the user to wait.
  final _tooMany = <CommandLane, String>{};

  @override
  ConsoleState build() => const ConsoleState();

  FutureProvider<List<Service>> get _services =>
      servicesProvider((serverId: _serverId, query: allServices));

  /// Runs [line] and returns whether it is in the output now. It is not when there is
  /// something to confirm first, see [confirm].
  Future<bool> run(String line) async {
    final typed = TypedCommand(line);
    if (typed.isEmpty || state.isChecking || state.question != null) {
      return false;
    }
    final text = line.trim();
    switch (typed.verb) {
      case null:
        _add(text, ConsoleProblem(Strings.unknownCommand(typed.word)));
      case ConsoleVerb.clear:
        clear();
      case ConsoleVerb.help:
        final services = ref.read(_services).value ?? const [];
        _add(text, ConsoleHelp(usableVerbs(services)));
      case ConsoleVerb.status:
        _showOverview(text).ignore();
      case final verb:
        return _runForService(text, typed, verb.action!);
    }
    return true;
  }

  void clear() => state = state._with(entries: const []);

  void cancel() => state = state._asking(null);

  void confirm() {
    final question = state.question;
    if (question == null) return;
    cancel();
    _send(question.line, question.action, question.service).ignore();
  }

  Future<void> _showOverview(String line) async {
    final id = _add(line, const ConsoleLoading());
    ConsoleResult result;
    try {
      final server = ref.refresh(serverProvider(_serverId).future);
      final services = ref.refresh(_services.future);
      await Future.wait([server, services]);
      result = ConsoleOverview(await server, await services);
    } on ApiException catch (error) {
      result = ConsoleProblem(error.message);
    }
    if (ref.mounted) _replace((entry) => entry.id == id, result);
  }

  Future<bool> _runForService(
    String line,
    TypedCommand typed,
    CommandAction action,
  ) async {
    String? problem;
    Service? service;
    void check(List<Service> services) {
      final found = typed.findIn(services);
      service = found.service;
      problem = found.problem;
    }

    try {
      check(ref.read(_services).value ?? await _load());
      if (!ref.mounted) return false;
      if (service case final known? when _refusal(action, known) != null) {
        // It may be the answer to something old.
        check(await _load());
        if (!ref.mounted) return false;
      }
    } on ApiException catch (error) {
      if (!ref.mounted) return false;
      problem = error.message;
      service = null;
    }

    if (service case final service?) problem = _refusal(action, service);
    if (problem case final problem?) {
      _add(line, ConsoleProblem(problem));
      return true;
    }
    if (action == CommandAction.stop || action == CommandAction.restart) {
      state = state._asking((line: line, action: action, service: service!));
      return false;
    }
    _send(line, action, service!).ignore();
    return true;
  }

  Future<List<Service>> _load() async {
    state = state._with(isChecking: true);
    try {
      return await ref.refresh(_services.future);
    } finally {
      if (ref.mounted) state = state._with(isChecking: false);
    }
  }

  String? _refusal(CommandAction action, Service service) {
    final lane = (serviceId: service.id, isLog: false);
    return refusalOf(
      action,
      service,
      isActive:
          ref.read(sendCommandProvider(lane)).busy ||
          ref.read(followedCommandProvider(lane)).activeOf(service) != null,
      ignoreStatus: _outdated.contains(service.id),
    );
  }

  Future<void> _send(String line, CommandAction action, Service service) async {
    final lane = (
      serviceId: service.id,
      isLog: action == CommandAction.logsTail,
    );
    _follow(lane);
    _add(line, ConsoleWaiting(lane));
    // A log that is on its way already is the answer to this line too.
    if (lane.isLog && !_openLogs.add(lane)) return;
    try {
      final sender = ref.read(sendCommandProvider(lane).notifier);
      final accepted = await sender.submit(action);
      if (!ref.mounted) return;
      if (!accepted) {
        // The backend is not asked again before the wait is over. Without a wait the
        // session has ended, and the login screen says why.
        _finishLane(
          lane,
          ConsoleProblem(_tooMany[lane] ?? Strings.errorSignedOut),
        );
      } else if (ref.read(serverProvider(_serverId)).value?.health ==
          ServerHealth.offline) {
        _updateWaiting(
          lane,
          (waiting) =>
              ConsoleWaiting(lane, status: waiting.status, isOffline: true),
        );
      }
    } on ApiException catch (error) {
      if (!ref.mounted) return;
      _finishLane(
        lane,
        error.code == ApiErrorCode.forbidden
            ? ConsoleDenied(action, service.name)
            : ConsoleProblem(error.message),
      );
      if (error.code == ApiErrorCode.rateLimited) {
        _tooMany[lane] = error.message;
        return;
      }
      // The server is gone for the user when it is not found either.
      if (error.code == ApiErrorCode.notFound) {
        ref.invalidate(serverProvider(_serverId));
      }
      await reload();
    }
  }

  /// Keeps the lane as long as the console, and shows how far its command is.
  void _follow(CommandLane lane) {
    if (state.lanes.contains(lane)) return;
    ref
      ..listen(sendCommandProvider(lane), (_, _) {})
      ..listen(followedCommandProvider(lane), (_, followed) {
        final status = followed.command?.status;
        if (status == null) return;
        _updateWaiting(
          lane,
          (waiting) => ConsoleWaiting(
            lane,
            status: status,
            isOffline: waiting.isOffline,
          ),
        );
      });
    state = state._with(lanes: {...state.lanes, lane});
  }

  /// Shows how the command of [lane] has ended and loads again what it has changed.
  /// Call [settled] a little later.
  Future<void> ended(CommandLane lane, Command command) async {
    final output = command.result?.output;
    final isRead = lane.isLog && command.status == CommandStatus.succeeded;
    _finishLane(lane, switch (output) {
      _ when !isRead => ConsoleOutcome(command),
      // Without `logs.read` the backend leaves it out.
      null => ConsoleDenied(command.action, command.serviceName),
      final output => ConsoleLog(
        const LineSplitter().convert(output.trimRight()),
      ),
    });
    if (!lane.isLog) _outdated.add(lane.serviceId);
    if (!lane.isLog || (isRead && output == null)) await reload();
  }

  /// The agent has had the time to report the new status of the service.
  Future<void> settled(String serviceId) async {
    _outdated.remove(serviceId);
    await reload();
  }

  /// The user may not see the command of [lane] any more.
  Future<void> lost(CommandLane lane) async {
    _finishLane(lane, const ConsoleProblem(Strings.errorNoAccess));
    if (ref.read(followedCommandProvider(lane)).command case final command?) {
      ref.read(followedCommandProvider(lane).notifier).end(command.id);
    }
    ref.invalidate(serverProvider(_serverId));
    await reload();
  }

  /// Loads the services again. When that fails, the known ones stay.
  Future<void> reload() async {
    try {
      final _ = await ref.refresh(_services.future);
    } on ApiException {
      // The next line that needs them says why.
    }
  }

  int _add(String line, ConsoleResult result) {
    final entries = [
      ...state.entries,
      ConsoleEntry(
        id: ++_lastId,
        line: line,
        time: ref.read(clockProvider)(),
        result: result,
      ),
    ];
    if (entries.length > _maxEntries) entries.removeAt(0);
    state = state._with(entries: entries);
    return _lastId;
  }

  void _replace(
    bool Function(ConsoleEntry entry) isMeant,
    ConsoleResult result,
  ) => state = state._with(
    entries: [
      for (final entry in state.entries)
        isMeant(entry)
            ? ConsoleEntry(
                id: entry.id,
                line: entry.line,
                time: entry.time,
                result: result,
              )
            : entry,
    ],
  );

  static bool _waitsFor(ConsoleEntry entry, CommandLane lane) =>
      switch (entry.result) {
        ConsoleWaiting(lane: final waited) => waited == lane,
        _ => false,
      };

  void _finishLane(CommandLane lane, ConsoleResult result) {
    _openLogs.remove(lane);
    _replace((entry) => _waitsFor(entry, lane), result);
  }

  void _updateWaiting(
    CommandLane lane,
    ConsoleWaiting Function(ConsoleWaiting waiting) change,
  ) {
    for (final entry in state.entries) {
      if (entry.result case final ConsoleWaiting waiting
          when waiting.lane == lane) {
        _replace((other) => other.id == entry.id, change(waiting));
      }
    }
  }
}
