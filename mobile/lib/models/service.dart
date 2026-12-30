import 'account.dart';
import 'enums.dart';
import 'json.dart';

class Service {
  const Service({
    required this.id,
    required this.serverId,
    required this.name,
    required this.kind,
    required this.image,
    required this.memLimitBytes,
    required this.status,
    required this.lastSeenAt,
    required this.capabilities,
    required this.activeCommand,
    this.groupName,
  });

  factory Service.fromJson(Json json) => Service(
    id: json.string('id'),
    serverId: json.string('server_id'),
    name: json.string('name'),
    kind: ServiceKind.parse(json.string('kind')),
    image: json.string('image'),
    memLimitBytes: json.integerOrNull('mem_limit_bytes'),
    status: ServiceStatus.parse(json.string('status')),
    lastSeenAt: json.time('last_seen_at'),
    capabilities: enumsFromCodes(
      Capability.values,
      json.strings('capabilities'),
    ),
    activeCommand: json.objectOrNull('active_command', ActiveCommand.fromJson),
    groupName: json.stringOrNull('group_name'),
  );

  final String id;
  final String serverId;
  final String name;
  final ServiceKind kind;
  final String image;

  /// `null` without a limit.
  final int? memLimitBytes;
  final ServiceStatus status;
  final DateTime lastSeenAt;

  /// What the user may do with this service. Which button makes sense also depends on
  /// [status] (docs/17, screen 9).
  final Set<Capability> capabilities;

  /// Unfinished start, stop or restart command.
  final ActiveCommand? activeCommand;

  /// Compose project, `null` outside Compose.
  final String? groupName;

  /// Counted as running (docs/17, 8).
  bool get isUp =>
      status == ServiceStatus.running || status == ServiceStatus.unhealthy;

  bool can(Capability capability) => capabilities.contains(capability);

  /// Whether the user has the permission for [action], whatever the [status] is.
  bool mayRun(CommandAction action) => switch (action) {
    CommandAction.start => can(Capability.serviceStart),
    CommandAction.stop => can(Capability.serviceStop),
    CommandAction.restart => can(Capability.serviceRestart),
    CommandAction.logsTail => can(Capability.logsRead),
    CommandAction.unknown => false,
  };

  /// What the user can do now: the permissions that make sense in this [status]
  /// (docs/17, 9).
  Set<CommandAction> get possibleActions => {
    for (final action in switch (status) {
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
      if (mayRun(action)) action,
  };
}

/// `Service.active_command`.
class ActiveCommand {
  const ActiveCommand({
    required this.id,
    required this.action,
    required this.status,
  });

  factory ActiveCommand.fromJson(Json json) => ActiveCommand(
    id: json.string('id'),
    action: CommandAction.parse(json.string('action')),
    status: CommandStatus.parse(json.string('status')),
  );

  final String id;
  final CommandAction action;
  final CommandStatus status;
}

class Command {
  const Command({
    required this.id,
    required this.serverId,
    required this.serviceId,
    required this.serviceName,
    required this.action,
    required this.args,
    required this.status,
    required this.requestedBy,
    required this.createdAt,
    required this.sentAt,
    required this.ackedAt,
    required this.finishedAt,
    required this.expiresAt,
    required this.result,
  });

  factory Command.fromJson(Json json) => Command(
    id: json.string('id'),
    serverId: json.string('server_id'),
    serviceId: json.string('service_id'),
    serviceName: json.string('service_name'),
    action: CommandAction.parse(json.string('action')),
    args: json.map('args'),
    status: CommandStatus.parse(json.string('status')),
    requestedBy: json.object('requested_by', UserRef.fromJson),
    createdAt: json.time('created_at'),
    sentAt: json.timeOrNull('sent_at'),
    ackedAt: json.timeOrNull('acked_at'),
    finishedAt: json.timeOrNull('finished_at'),
    expiresAt: json.time('expires_at'),
    result: json.objectOrNull('result', CommandResult.fromJson),
  );

  final String id;
  final String serverId;
  final String serviceId;
  final String serviceName;
  final CommandAction action;
  final Map<String, Object?> args;
  final CommandStatus status;
  final UserRef requestedBy;
  final DateTime createdAt;
  final DateTime? sentAt;
  final DateTime? ackedAt;
  final DateTime? finishedAt;
  final DateTime expiresAt;
  final CommandResult? result;
}

class CommandResult {
  const CommandResult({
    required this.success,
    required this.message,
    required this.output,
  });

  factory CommandResult.fromJson(Json json) => CommandResult(
    success: json.boolean('success'),
    message: json.stringOrNull('message'),
    output: json.stringOrNull('output'),
  );

  final bool success;
  final String? message;

  /// Log text. Only for log commands, and only while the user may read the logs.
  final String? output;
}
