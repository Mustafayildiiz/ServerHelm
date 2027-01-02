import 'json.dart';

/// Code used by the `unknown` members. It never comes from the API, so a real code
/// cannot match it by accident.
const _unknown = '';

/// `Server.status`: state of the connection to the agent.
enum ServerStatus implements ApiEnum {
  pending('pending'),
  online('online'),
  offline('offline'),
  unknown(_unknown);

  const ServerStatus(this.code);
  factory ServerStatus.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

/// `Server.health`: what the server lists show and filter by.
enum ServerHealth implements ApiEnum {
  ok('ok'),
  warning('warning'),
  offline('offline'),
  pending('pending'),
  unknown(_unknown);

  const ServerHealth(this.code);
  factory ServerHealth.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum ServiceStatus implements ApiEnum {
  running('running'),
  stopped('stopped'),
  restarting('restarting'),
  unhealthy('unhealthy'),
  missing('missing'),
  unknown(_unknown);

  const ServiceStatus(this.code);
  factory ServiceStatus.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum ServiceKind implements ApiEnum {
  container('container'),
  gameServer('game_server'),
  unknown(_unknown);

  const ServiceKind(this.code);
  factory ServiceKind.parse(String code) => enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum CommandAction implements ApiEnum {
  start('start'),
  stop('stop'),
  restart('restart'),
  logsTail('logs_tail'),
  unknown(_unknown);

  const CommandAction(this.code);
  factory CommandAction.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum CommandStatus implements ApiEnum {
  queued('queued'),
  sent('sent'),
  acked('acked'),
  succeeded('succeeded'),
  failed('failed'),
  rejected('rejected'),
  timeout('timeout'),
  unknown(_unknown);

  const CommandStatus(this.code);
  factory CommandStatus.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;

  /// The command will not change any more, so polling can stop. An unknown status
  /// counts as final too: nothing here could tell when to stop.
  bool get isFinal => switch (this) {
    queued || sent || acked => false,
    succeeded || failed || rejected || timeout || unknown => true,
  };
}

/// A member's role. Only for labels and role chips: what a user may do comes from
/// `capabilities` and `can_*` (docs/08).
enum Role implements ApiEnum {
  owner('owner'),
  admin('admin'),
  operator('operator'),
  viewer('viewer'),
  unknown(_unknown);

  const Role(this.code);
  factory Role.parse(String code) => enumFromCode(values, code, unknown);

  @override
  final String code;
}

/// Permission codes that change what the app shows. Codes it has no use for, such as
/// those of V2 features, are left out while parsing.
/// How far a permission of a member reaches.
enum GrantScope implements ApiEnum {
  none('none'),
  services('services'),
  all('all'),
  unknown(_unknown);

  const GrantScope(this.code);
  factory GrantScope.parse(String code) => enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum Capability implements ApiEnum {
  serverView('server.view'),
  serverManage('server.manage'),
  serviceView('service.view'),
  serviceStart('service.start'),
  serviceStop('service.stop'),
  serviceRestart('service.restart'),
  logsRead('logs.read'),
  commandHistory('command.history'),
  memberManage('member.manage'),
  alertManage('alert.manage'),
  alertAck('alert.ack'),
  reportView('report.view'),
  auditRead('audit.read'),
  terminalOpen('terminal.open');

  const Capability(this.code);

  @override
  final String code;
}

/// Whether the terminal of a server can be opened (`Server.terminal`).
enum TerminalAvailability implements ApiEnum {
  /// Nobody has enabled it on the server.
  disabled('disabled'),
  offline('offline'),
  ready('ready'),
  unknown(_unknown);

  const TerminalAvailability(this.code);
  factory TerminalAvailability.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

/// Why a terminal has ended (docs/20, Bağlantı).
enum TerminalEndReason implements ApiEnum {
  exit('exit'),
  closedByUser('closed_by_user'),
  idle('idle'),
  maxDuration('max_duration'),
  accessRevoked('access_revoked'),
  serverOffline('server_offline'),
  notConnected('not_connected'),
  connectionLost('connection_lost'),
  replaced('replaced'),
  serverError('server_error'),
  unknown(_unknown);

  const TerminalEndReason(this.code);
  factory TerminalEndReason.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

/// Kind of an alert or an alert rule (`metric`, `alert_kinds`).
enum AlertKind implements ApiEnum {
  cpu('cpu'),
  mem('mem'),
  disk('disk'),
  temp('temp'),
  agentOffline('agent_offline'),
  serviceDown('service_down'),
  unknown(_unknown);

  const AlertKind(this.code);
  factory AlertKind.parse(String code) => enumFromCode(values, code, unknown);

  /// Compares a measured value with a threshold. The other kinds have neither.
  bool get isMetric => const {cpu, mem, disk, temp}.contains(this);

  @override
  final String code;
}

enum AlertOperator implements ApiEnum {
  above('gt'),
  below('lt'),
  unknown(_unknown);

  const AlertOperator(this.code);
  factory AlertOperator.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum AlertSeverity implements ApiEnum {
  warning('warning'),
  critical('critical'),
  unknown(_unknown);

  const AlertSeverity(this.code);
  factory AlertSeverity.parse(String code) =>
      enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum AlertStatus implements ApiEnum {
  open('open'),
  acknowledged('acknowledged'),
  resolved('resolved'),
  unknown(_unknown);

  const AlertStatus(this.code);
  factory AlertStatus.parse(String code) => enumFromCode(values, code, unknown);

  @override
  final String code;
}

enum AuditResult implements ApiEnum {
  success('success'),
  denied('denied'),
  failed('failed'),
  unknown(_unknown);

  const AuditResult(this.code);
  factory AuditResult.parse(String code) => enumFromCode(values, code, unknown);

  @override
  final String code;
}

/// `range` of `GET /servers/{id}/metrics`.
enum MetricsRange implements ApiEnum {
  hour('1h', Duration(hours: 1)),
  day('24h', Duration(hours: 24)),
  week('7d', Duration(days: 7));

  const MetricsRange(this.code, this.length);

  @override
  final String code;
  final Duration length;
}
