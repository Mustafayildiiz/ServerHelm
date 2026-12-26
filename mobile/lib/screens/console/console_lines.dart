import '../../core/format.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/console_provider.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import '../services/service_commands.dart';

/// How the console writes [result] (docs/17, 26).
List<ConsoleLine> consoleLines(ConsoleResult result) => switch (result) {
  ConsoleLoading() => const [
    ConsoleLine(Strings.loading, icon: AppIcons.clock),
  ],
  ConsoleOverview(:final server, :final services) => [
    ConsoleLine(_serverText(server)),
    if (services.isEmpty) const ConsoleLine(Strings.noServices),
    for (final service in services) _serviceLine(service),
  ],
  ConsoleHelp(:final verbs) => [
    for (final verb in verbs) ConsoleLine(verb.description, name: verb.name),
  ],
  ConsoleWaiting(:final lane, :final status, :final isOffline) => [
    ConsoleLine(
      lane.isLog
          ? Strings.fetchingLog
          : Strings.inProgress(commandStatusLabel(status)),
      icon: AppIcons.clock,
    ),
    if (isOffline) const ConsoleLine(Strings.commandOffline),
  ],
  ConsoleOutcome(:final command) => [
    ConsoleLine.status(
      command.status == CommandStatus.succeeded
          ? StatusKind.success
          : StatusKind.error,
      outcomeText(command, command.serviceName),
    ),
  ],
  ConsoleLog(lines: []) => const [ConsoleLine(Strings.logEmpty)],
  ConsoleLog(:final lines) => [for (final line in lines) ConsoleLine.log(line)],
  ConsoleDenied(:final action, :final service) => [
    ConsoleLine.status(StatusKind.error, deniedText(action, service)),
  ],
  ConsoleProblem(:final message) => [
    ConsoleLine.status(StatusKind.error, message),
  ],
};

String _serverText(Server server) {
  final metrics = server.latestMetrics;
  return switch (server.health) {
    ServerHealth.offline => Strings.offlineText,
    ServerHealth.pending => Strings.healthPending,
    _ => Strings.serverValues(
      formatPercent(metrics?.cpuPct),
      formatPercent(metrics?.memPct),
      formatPercent(metrics?.diskPct),
    ),
  };
}

ConsoleLine _serviceLine(Service service) {
  final badge = serviceBadge(service.status);
  return ConsoleLine(
    badge.label,
    name: service.name,
    icon: badge.icon ?? badge.kind.icon,
    kind: badge.kind,
  );
}
