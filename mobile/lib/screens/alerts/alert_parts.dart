import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/alert_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// `Row/Alert` of [alert], built again only when it changes. With [onAction] it has the
/// buttons that the user may use now.
class AlertTile extends StatelessWidget {
  const AlertTile({
    super.key,
    required this.alert,
    required this.now,
    this.onTap,
    this.onAction,
  });

  final Alert alert;
  final DateTime now;
  final VoidCallback? onTap;
  final ValueChanged<AlertAction>? onAction;

  @override
  Widget build(BuildContext context) => Keep(
    value: (
      label: alertLabel(alert),
      title: alert.title,
      subtitle: Strings.alertSubtitle(
        alert.serverName,
        formatElapsed(alert.openedAt, now),
      ),
      actions: onAction == null ? AlertActions.none : AlertActions.of(alert),
    ),
    builder: (context, shown) {
      final (kind, severity) = shown.label;
      return AlertRow(
        kind: kind,
        severity: severity,
        title: shown.title,
        subtitle: shown.subtitle,
        onTap: onTap,
        actions: alertButtons(alert.id, shown.actions, onAction),
      );
    },
  );
}

/// What the user may do with an alert. `can_ack` is only the permission, so the status
/// counts too.
enum AlertActions {
  none,
  resolve,
  acknowledgeAndResolve;

  factory AlertActions.of(Alert alert) => switch (alert.status) {
    AlertStatus.open when alert.canAck => acknowledgeAndResolve,
    AlertStatus.acknowledged when alert.canAck => resolve,
    _ => none,
  };
}

/// "Onayla" and "Çöz". On screen 24 "Çöz" is the main button.
List<Widget> alertButtons(
  String alertId,
  AlertActions actions,
  ValueChanged<AlertAction>? onAction, {
  bool resolveIsPrimary = false,
}) => [
  if (actions == AlertActions.acknowledgeAndResolve)
    _AlertButton(
      alertId: alertId,
      action: AlertAction.acknowledge,
      label: Strings.acknowledge,
      onAction: onAction,
    ),
  if (actions != AlertActions.none)
    _AlertButton(
      alertId: alertId,
      action: AlertAction.resolve,
      label: Strings.resolve,
      isPrimary: resolveIsPrimary,
      onAction: onAction,
    ),
];

class _AlertButton extends ConsumerWidget {
  const _AlertButton({
    required this.alertId,
    required this.action,
    required this.label,
    this.isPrimary = false,
    required this.onAction,
  });

  final String alertId;
  final AlertAction action;
  final String label;
  final bool isPrimary;
  final ValueChanged<AlertAction>? onAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = alertActionProvider(alertId);
    final busy = ref.watch(provider.select((form) => form.busy));
    return AppButton(
      label: label,
      variant: isPrimary
          ? AppButtonVariant.primary
          : AppButtonVariant.secondary,
      busy: busy && ref.read(provider.notifier).running == action,
      onPressed: busy ? null : () => onAction?.call(action),
    );
  }
}

/// Sends [action] and says how it ended. [reload] is called when the screen shows an
/// alert that somebody else has changed.
Future<void> changeAlert(
  BuildContext context,
  WidgetRef ref,
  String alertId,
  AlertAction action, {
  required VoidCallback reload,
}) async {
  final done = await showChangeResult(
    context,
    ref.read(alertActionProvider(alertId).notifier).submit(action),
    reload: reload,
  );
  if (!done || !context.mounted) return;
  showGlassSnackbar(context, switch (action) {
    AlertAction.acknowledge => Strings.alertAcknowledged,
    AlertAction.resolve => Strings.alertResolvedNow,
  });
}
