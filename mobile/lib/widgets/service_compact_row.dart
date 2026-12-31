import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'alert_row.dart';
import 'app_icon_button.dart';
import 'service_row.dart';
import 'status_badge.dart';
import 'tappable.dart';

/// `Row/ServiceCompact`: a service in a list group, with one button at most.
class ServiceCompactRow extends StatelessWidget {
  const ServiceCompactRow({
    super.key,
    required this.name,
    required this.badge,
    this.statusText,
    this.action,
    required this.onTap,
  });

  final String name;

  /// Only its icon is drawn, with [statusText] or its label below the name.
  final StatusBadge badge;

  /// State of the running command, for example "Başlat · Kuyrukta".
  final String? statusText;

  /// Without one there is an arrow in its place.
  final ServiceAction? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TappableSurface(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s12,
        AppSpacing.s8,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.touch),
        child: Row(
          spacing: AppSpacing.s12,
          children: [
            Expanded(
              child: _StatusLine(
                badge: badge,
                title: name,
                detail: statusText ?? badge.label,
              ),
            ),
            if (action case final action?)
              AppIconButton(
                icon: action.icon,
                label: action.label,
                danger: action.danger,
                onPressed: action.onPressed,
              )
            else
              const RowCaret(),
          ],
        ),
      ),
    ),
  );
}

/// `Row/Command`: a command that was given, in a list group.
class CommandRow extends StatelessWidget {
  const CommandRow({
    super.key,
    required this.badge,
    required this.title,
    required this.detail,
  });

  /// Only its icon is drawn; [detail] names what is not a success.
  final StatusBadge badge;

  /// Service and action, for example "minecraft · Başlat".
  final String title;

  /// Who and when, for example "Emre, 2 sa önce".
  final String detail;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s16,
        vertical: AppSpacing.s12,
      ),
      child: _StatusLine(badge: badge, title: title, detail: detail),
    ),
  );
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.badge,
    required this.title,
    required this.detail,
  });

  final StatusBadge badge;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.s12,
    children: [
      // The text says it.
      ExcludeSemantics(child: StatusIcon(badge)),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.bodyStrong),
            Text(
              detail,
              style: AppText.footnote.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
