import '../core/format.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../models/models.dart';
import '../widgets/widgets.dart';

/// How the screens write the values of the API (docs/18, Durum etiketleri).
///
/// A value that this version does not know is shown as `-`.
StatusBadge healthBadge(ServerHealth health) => switch (health) {
  ServerHealth.ok => const StatusBadge(
    kind: StatusKind.success,
    label: Strings.healthOk,
  ),
  ServerHealth.warning => const StatusBadge(
    kind: StatusKind.warning,
    label: Strings.healthWarning,
  ),
  ServerHealth.offline => const StatusBadge(
    kind: StatusKind.neutral,
    label: Strings.healthOffline,
  ),
  ServerHealth.pending => const StatusBadge(
    kind: StatusKind.neutral,
    label: Strings.healthPending,
    icon: AppIcons.clock,
  ),
  ServerHealth.unknown => const StatusBadge(
    kind: StatusKind.neutral,
    label: noValue,
    icon: AppIcons.info,
  ),
};

/// Colour and label of an alert that is not resolved.
(StatusKind, String) severityLabel(AlertSeverity severity) =>
    switch (severity) {
      AlertSeverity.warning => (StatusKind.warning, Strings.severityWarning),
      AlertSeverity.critical => (StatusKind.error, Strings.severityCritical),
      AlertSeverity.unknown => (StatusKind.warning, noValue),
    };

/// Icon colour and spoken label of [alert] in a list or on its own page.
(StatusKind, String) alertLabel(Alert alert) =>
    alert.status == AlertStatus.resolved
    ? (StatusKind.success, Strings.alertResolved)
    : severityLabel(alert.severity);

/// The kinds of alerts in the order of docs/17, without the unknown one.
const alertKinds = [
  AlertKind.cpu,
  AlertKind.mem,
  AlertKind.disk,
  AlertKind.temp,
  AlertKind.agentOffline,
  AlertKind.serviceDown,
];

String alertKindLabel(AlertKind kind) => switch (kind) {
  AlertKind.cpu => Strings.cpu,
  AlertKind.mem => Strings.ram,
  AlertKind.disk => Strings.disk,
  AlertKind.temp => Strings.temperature,
  AlertKind.agentOffline => Strings.kindAgentOffline,
  AlertKind.serviceDown => Strings.kindServiceDown,
  AlertKind.unknown => noValue,
};

/// A threshold in the unit of [kind]: `%90`, `75 °C`.
String formatThreshold(AlertKind kind, num? value) => switch (value) {
  null => noValue,
  final value when kind == AlertKind.temp => '${formatNumber(value)} °C',
  final value => '%${formatNumber(value)}',
};

/// One line about [rule]: "CPU > %90 · 5 dk", "Servis durdu · minecraft".
/// [serviceName] is needed only for a rule about one service.
String ruleSummary(AlertRule rule, {String? serviceName}) {
  final kind = alertKindLabel(rule.kind);
  final duration = formatDuration(rule.durationSeconds);
  return switch (rule.kind) {
    AlertKind.serviceDown => Strings.withDetail(
      kind,
      rule.serviceId == null ? Strings.allServices : serviceName ?? noValue,
    ),
    final metric when metric.isMetric => Strings.withDetail(
      '$kind ${rule.operator == AlertOperator.below ? '<' : '>'} '
      '${formatThreshold(metric, rule.threshold)}',
      duration,
    ),
    _ => Strings.withDetail(kind, duration),
  };
}

String actionLabel(CommandAction action) => switch (action) {
  CommandAction.start => Strings.actionStart,
  CommandAction.stop => Strings.actionStop,
  CommandAction.restart => Strings.actionRestart,
  CommandAction.logsTail => Strings.actionLog,
  CommandAction.unknown => noValue,
};

String serviceStatusLabel(ServiceStatus status) => switch (status) {
  ServiceStatus.running => Strings.statusRunning,
  ServiceStatus.stopped => Strings.statusStopped,
  ServiceStatus.restarting => Strings.statusRestarting,
  ServiceStatus.unhealthy => Strings.statusUnhealthy,
  ServiceStatus.missing => Strings.statusMissing,
  ServiceStatus.unknown => noValue,
};

StatusBadge serviceBadge(ServiceStatus status) {
  final (kind, icon) = switch (status) {
    ServiceStatus.running => (StatusKind.success, null),
    ServiceStatus.stopped => (StatusKind.neutral, AppIcons.stop),
    ServiceStatus.restarting => (StatusKind.warning, AppIcons.arrowClockwise),
    ServiceStatus.unhealthy => (StatusKind.warning, null),
    ServiceStatus.missing => (StatusKind.neutral, AppIcons.xCircle),
    ServiceStatus.unknown => (StatusKind.neutral, AppIcons.info),
  };
  return StatusBadge(kind: kind, label: serviceStatusLabel(status), icon: icon);
}

String serviceKindLabel(ServiceKind kind) => switch (kind) {
  ServiceKind.container => Strings.kindContainer,
  ServiceKind.gameServer => Strings.kindGameServer,
  ServiceKind.unknown => noValue,
};

String commandStatusLabel(CommandStatus status) => switch (status) {
  CommandStatus.queued => Strings.commandQueued,
  CommandStatus.sent => Strings.commandSent,
  CommandStatus.acked => Strings.commandAcked,
  CommandStatus.succeeded => Strings.commandSucceeded,
  CommandStatus.failed => Strings.commandFailed,
  CommandStatus.rejected => Strings.commandRejected,
  CommandStatus.timeout => Strings.commandTimeout,
  CommandStatus.unknown => noValue,
};

StatusBadge commandBadge(CommandStatus status) {
  final (kind, icon) = switch (status) {
    CommandStatus.queued ||
    CommandStatus.sent ||
    CommandStatus.acked => (StatusKind.neutral, AppIcons.clock),
    CommandStatus.succeeded => (StatusKind.success, null),
    CommandStatus.failed || CommandStatus.rejected => (StatusKind.error, null),
    CommandStatus.timeout => (StatusKind.warning, null),
    CommandStatus.unknown => (StatusKind.neutral, AppIcons.info),
  };
  return StatusBadge(kind: kind, label: commandStatusLabel(status), icon: icon);
}

String terminalLabel(TerminalAvailability terminal) => switch (terminal) {
  TerminalAvailability.ready => Strings.fullAccess,
  TerminalAvailability.offline => Strings.notConnected,
  TerminalAvailability.disabled => Strings.terminalOff,
  TerminalAvailability.unknown => noValue,
};

/// Why a terminal has ended (docs/20, 31).
String terminalEndText(TerminalEndReason reason) => switch (reason) {
  TerminalEndReason.exit ||
  TerminalEndReason.closedByUser ||
  TerminalEndReason.unknown => Strings.terminalEnded,
  TerminalEndReason.idle => Strings.terminalIdle,
  TerminalEndReason.maxDuration => Strings.terminalMaxDuration,
  TerminalEndReason.accessRevoked => Strings.terminalRevoked,
  TerminalEndReason.serverOffline ||
  TerminalEndReason.notConnected => Strings.terminalUnreachable,
  TerminalEndReason.connectionLost => Strings.terminalLost,
  TerminalEndReason.replaced => Strings.terminalReplaced,
  TerminalEndReason.serverError => Strings.terminalError,
};

String roleLabel(Role role) => switch (role) {
  Role.owner => Strings.roleOwner,
  Role.admin => Strings.roleAdmin,
  Role.operator => Strings.roleOperator,
  Role.viewer => Strings.roleViewer,
  Role.unknown => noValue,
};

/// What the role allows, for somebody who is invited (docs/17, 25).
String? roleDescription(Role role) => switch (role) {
  Role.admin => Strings.roleAdminText,
  Role.operator => Strings.roleOperatorText,
  Role.viewer => Strings.roleViewerText,
  Role.owner || Role.unknown => null,
};

/// What a member may do, in a few words (docs/17, 12).
String memberSummary(Role role, {required bool customized}) => switch (role) {
  Role.owner => Strings.summaryOwner,
  _ when customized => Strings.summaryCustomized,
  Role.admin => Strings.summaryAdmin,
  Role.operator => Strings.summaryOperator,
  Role.viewer => Strings.summaryViewer,
  Role.unknown => noValue,
};

/// What a preset allows (docs/17, 13).
String? presetDescription(Role role) => switch (role) {
  Role.admin => Strings.presetAdminText,
  Role.operator => Strings.presetOperatorText,
  Role.viewer => Strings.presetViewerText,
  Role.owner || Role.unknown => null,
};

StatusBadge auditBadge(AuditResult result) => switch (result) {
  AuditResult.success => const StatusBadge(
    kind: StatusKind.success,
    label: Strings.auditSucceeded,
  ),
  AuditResult.denied => const StatusBadge(
    kind: StatusKind.error,
    label: Strings.auditDenied,
  ),
  AuditResult.failed => const StatusBadge(
    kind: StatusKind.error,
    label: Strings.auditFailedResult,
  ),
  AuditResult.unknown => const StatusBadge(
    kind: StatusKind.neutral,
    label: noValue,
    icon: AppIcons.info,
  ),
};

/// Who did what, as one sentence (docs/18, Denetim cümleleri).
///
/// Nothing in the metadata is certain: a missing or unknown value is shown as `-`, and
/// what this version cannot name gets the general sentence.
String auditSentence(AuditLog log) {
  String text(String key) => switch (log.metadata[key]) {
    final String text when text.trim().isNotEmpty => text,
    _ => noValue,
  };
  String role(String key) => roleLabel(Role.parse(text(key)));
  String kind() => alertKindLabel(AlertKind.parse(text('metric')));
  final service = text('service_name');
  final command = CommandAction.parse(text('action'));

  String by(String what) =>
      Strings.auditBy(log.actor?.displayName ?? Strings.system, what);
  final unknown = by(Strings.auditUnknown);

  return switch (log.action) {
    'server.created' => by(Strings.auditServerCreated(text('name'))),
    'server.updated' => by(Strings.auditServerUpdated),
    'server.deleted' => by(Strings.auditServerDeleted(text('name'))),
    'agent.paired' => by(Strings.auditAgentPaired),
    'agent.revoked' => by(Strings.auditAgentRevoked),
    'command.created' when command != CommandAction.unknown => by(
      Strings.auditCommandCreated(service, actionLabel(command)),
    ),
    'command.finished' when log.result == AuditResult.success =>
      switch (command) {
        CommandAction.start => by(Strings.auditStarted(service)),
        CommandAction.stop => by(Strings.auditStopped(service)),
        CommandAction.restart => by(Strings.auditRestarted(service)),
        CommandAction.logsTail => by(Strings.auditReadLog(service)),
        CommandAction.unknown => unknown,
      },
    'command.finished' when log.result == AuditResult.failed =>
      Strings.auditCommandFailed(
        service,
        actionLabel(command),
        commandStatusLabel(CommandStatus.parse(text('status'))),
      ),
    'command.denied' => switch (command) {
      CommandAction.start => by(Strings.auditStartDenied(service)),
      CommandAction.stop => by(Strings.auditStopDenied(service)),
      CommandAction.restart => by(Strings.auditRestartDenied(service)),
      CommandAction.logsTail => by(Strings.auditLogDenied(service)),
      CommandAction.unknown => unknown,
    },
    'member.joined' => Strings.auditJoined(text('member_name'), role('role')),
    'member.account_deleted' => Strings.auditAccountDeleted(role('role')),
    'member.removed' => by(Strings.auditRemoved(text('member_name'))),
    'member.role_changed' => by(
      Strings.auditRoleChanged(
        text('member_name'),
        role('old_role'),
        role('new_role'),
      ),
    ),
    'member.permissions_changed' => by(
      Strings.auditPermissionsChanged(text('member_name')),
    ),
    'service_permission.updated' => by(
      Strings.auditPermissionUpdated(text('member_name'), service),
    ),
    'invite.created' => by(Strings.auditInviteCreated(role('role'))),
    'invite.revoked' => by(Strings.auditInviteRevoked(role('role'))),
    'alert_rule.created' => by(Strings.auditRuleCreated(kind())),
    'alert_rule.updated' => by(Strings.auditRuleUpdated(kind())),
    'alert_rule.deleted' => by(Strings.auditRuleDeleted(kind())),
    'alert.acknowledged' => by(Strings.auditAcknowledged(text('title'))),
    'alert.resolved' => by(Strings.auditResolved(text('title'))),
    // Done on the server itself, by nobody the app knows.
    'terminal.enabled' => Strings.auditTerminalEnabled,
    'terminal.disabled' => Strings.auditTerminalDisabled,
    'terminal.opened' => by(Strings.auditTerminalOpened),
    'terminal.closed' => by(
      Strings.auditTerminalClosed(switch (log.metadata['duration_s']) {
        final num seconds => formatTotalTime(
          Duration(seconds: seconds.round()),
        ),
        _ => noValue,
      }),
    ),
    'terminal.denied' => by(
      Strings.auditTerminalDenied(switch (log.metadata['reason']) {
        'forbidden' => Strings.auditNoPermission,
        'password' => Strings.auditWrongPassword,
        _ => noValue,
      }),
    ),
    _ => unknown,
  };
}
