import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_icon_button.dart';
import 'list_group.dart';
import 'status_badge.dart';
import 'title_with_badge.dart';

/// Button of a [ServiceRow]. An action the user must not see is left out of the
/// list; an action that is only blocked for now has `onPressed: null`.
class ServiceAction {
  const ServiceAction.log({required this.onPressed})
    : icon = AppIcons.scroll,
      label = Strings.actionLog,
      danger = false,
      _order = 0;

  const ServiceAction.start({required this.onPressed})
    : icon = AppIcons.play,
      label = Strings.actionStart,
      danger = false,
      _order = 1;

  const ServiceAction.restart({required this.onPressed})
    : icon = AppIcons.arrowClockwise,
      label = Strings.actionRestart,
      danger = false,
      _order = 2;

  const ServiceAction.stop({required this.onPressed})
    : icon = AppIcons.stop,
      label = Strings.actionStop,
      danger = true,
      _order = 3;

  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback? onPressed;
  final int _order;
}

/// `Row/Service`. The buttons always follow the design order (log, start,
/// restart, stop); without any the button line disappears.
class ServiceRow extends StatelessWidget {
  const ServiceRow({
    super.key,
    required this.name,
    required this.detail,
    required this.badge,
    this.actions = const [],
    this.statusText,
    this.onTap,
  });

  final String name;

  /// Image and memory limit, for example `itzg/minecraft-server · 2 GB RAM`.
  final String detail;
  final StatusBadge badge;
  final List<ServiceAction> actions;

  /// State of the running command, for example "Kuyrukta…".
  final String? statusText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ordered = [...actions]..sort((a, b) => a._order - b._order);
    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s12,
        children: [
          TitleWithBadge(
            title: Text(name, style: AppText.headline),
            badge: badge,
            badgeLabel: badge.label,
            unbroken: name,
          ),
          Text(
            detail,
            style: AppText.code.copyWith(color: colors.textSecondary),
          ),
          if (ordered.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                for (final action in ordered)
                  AppIconButton(
                    icon: action.icon,
                    label: action.label,
                    danger: action.danger,
                    onPressed: action.onPressed,
                  ),
              ],
            ),
          if (statusText case final statusText?)
            Semantics(
              liveRegion: true,
              child: Text(
                statusText,
                style: AppText.footnote.copyWith(color: colors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}
