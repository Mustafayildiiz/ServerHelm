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
