/// The command line of the console (docs/17, 26): what a typed line means, what can be
/// suggested and what is answered without asking the backend.
///
/// This is not a shell: only the words of [ConsoleVerb] lead anywhere.
library;

import '../models/models.dart';
import 'strings.dart';
import 'turkish_text.dart';

/// The words that can be typed, in the order of the suggestions.
enum ConsoleVerb {
  status(null, Strings.helpStatus),
  logs(CommandAction.logsTail, Strings.helpLogs),
  restart(CommandAction.restart, Strings.helpRestart),
  start(CommandAction.start, Strings.helpStart),
  stop(CommandAction.stop, Strings.helpStop),
  help(null, Strings.helpHelp),
  clear(null, Strings.helpClear);

  const ConsoleVerb(this.action, this.description);

  /// What it does with a service, `null` for a word that needs no service.
  final CommandAction? action;

  /// Shown by [help].
  final String description;
}

/// A typed line in its two parts. The first word is the command, all the rest is the
/// name of a service, which may contain spaces.
class TypedCommand {
  factory TypedCommand(String line) {
    final text = line.trim();
    final space = text.indexOf(RegExp(r'\s'));
    return space < 0
        ? TypedCommand._(text, '')
        : TypedCommand._(
            text.substring(0, space),
            text.substring(space).trimLeft(),
          );
  }

  TypedCommand._(this.word, this.service)
    : verb = ConsoleVerb.values
          .where((verb) => verb.name == foldTurkish(word))
          .firstOrNull;

  final String word;
  final String service;

  /// `null` for an unknown word.
  final ConsoleVerb? verb;

  bool get isEmpty => word.isEmpty;

  /// The service that is meant, or why there is none. Only for a [verb] with an action.
  ({Service? service, String? problem}) findIn(List<Service> services) {
    if (service.isEmpty) {
      return (
        service: null,
        problem: Strings.whichService(verb!.name, services.firstOrNull?.name),
      );
    }
    final name = foldTurkish(service);
    final found = [
      for (final candidate in services)
        if (foldTurkish(candidate.name.trim()) == name) candidate,
    ];
    return switch (found) {
      [] => (service: null, problem: Strings.unknownService(service)),
      [final only] => (service: only, problem: null),
      _ => (service: null, problem: Strings.ambiguousService(service)),
    };
  }
}

/// Why [action] makes no sense for [service] now, or `null`.
///
/// It says nothing about permissions: those are up to the backend. [isActive] is whether
/// a start, stop or restart has not ended yet. With [ignoreStatus] the status is known
/// to be old.
String? refusalOf(
  CommandAction action,
  Service service, {
  required bool isActive,
  bool ignoreStatus = false,
}) {
  final name = service.name;
  return switch ((action, service.status)) {
    (_, ServiceStatus.missing) => Strings.errorServiceMissing,
    (CommandAction.logsTail, _) => null,
    _ when isActive => Strings.errorCommandInProgress,
    _ when ignoreStatus => null,
    (CommandAction.start, ServiceStatus.running || ServiceStatus.unhealthy) =>
      Strings.alreadyRunning(name),
    (CommandAction.start || CommandAction.restart, ServiceStatus.restarting) =>
      Strings.stillRestarting(name),
    (CommandAction.stop || CommandAction.restart, ServiceStatus.stopped) =>
      Strings.alreadyStopped(
        name,
        canStart: service.mayRun(CommandAction.start),
      ),
    _ => null,
  };
}

/// The commands that the user may use here. Those for services need the permission for
/// at least one of [services].
List<ConsoleVerb> usableVerbs(List<Service> services) => [
  for (final verb in ConsoleVerb.values)
    if (verb.action case final action?) ...[
      if (services.any((service) => service.mayRun(action))) verb,
    ] else
      verb,
];

/// A tap on [label] runs [line], or only writes it when something is missing.
typedef ConsoleSuggestion = ({String label, String line, bool runs});

/// What goes with the text typed so far, or the [hint] why nothing does.
typedef ConsoleSuggestions = ({List<ConsoleSuggestion> items, String? hint});

ConsoleSuggestions suggestFor(
  String input,
  List<Service> services, {
  required bool Function(Service service) isActive,
}) {
  final typed = TypedCommand(input);
  final verb = typed.verb;
  final action = verb?.action;
  final isWordDone = input.trimLeft().contains(RegExp(r'\s'));
  if (isWordDone && action != null) {
    return _suggestServices(verb!, action, typed.service, services, isActive);
  }

  final word = foldTurkish(typed.word);
  final items = [
    for (final verb in usableVerbs(services))
      if (isWordDone ? verb.name == word : verb.name.startsWith(word))
        (
          label: verb.name,
          line: verb.action == null ? verb.name : '${verb.name} ',
          runs: verb.action == null,
        ),
  ];
  return (items: items, hint: items.isEmpty ? Strings.noSuchCommand : null);
}

ConsoleSuggestions _suggestServices(
  ConsoleVerb verb,
  CommandAction action,
  String text,
  List<Service> services,
  bool Function(Service service) isActive,
) {
  final names = <String, int>{};
  for (final service in services) {
    names.update(_key(service), (count) => count + 1, ifAbsent: () => 1);
  }
  final possible = [
    for (final service in services)
      if (names[_key(service)] == 1 &&
          service.possibleActions.contains(action) &&
          (action == CommandAction.logsTail || !isActive(service)))
        service,
  ];
  if (possible.isEmpty) {
    return (
      items: const [],
      hint: action == CommandAction.start
          ? Strings.nothingToStart
          : Strings.nothingToControl,
    );
  }
  final items = [
    for (final service in possible)
      if (_key(service).contains(foldTurkish(text)))
        (label: service.name, line: '${verb.name} ${service.name}', runs: true),
  ];
  return (items: items, hint: items.isEmpty ? Strings.noMatchingService : null);
}

String _key(Service service) => foldTurkish(service.name.trim());
