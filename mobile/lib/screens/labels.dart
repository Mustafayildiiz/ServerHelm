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
