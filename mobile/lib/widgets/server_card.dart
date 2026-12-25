import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme/theme.dart';
import 'app_icon_button.dart';
import 'list_group.dart';
import 'meter.dart';
import 'status_badge.dart';

/// `Card/Server`: status icon, name, optional edit button, meters and a note.
class ServerCard extends StatelessWidget {
  const ServerCard({
    super.key,
    required this.name,
    this.subtitle,
    required this.status,
    this.meters = const [],
    this.isOffline = false,
    this.note,
    this.editLabel,
    this.onEdit,
    this.onTap,
  });

  final String name;

  /// Uptime or the time of the last contact, `null` when the agent never reported.
  final String? subtitle;

  /// Only its icon is drawn; a screen reader says the label.
  final StatusBadge status;

  /// Label and percentage; an unknown value is shown as "-". Empty for a server whose
  /// agent never reported.
  final List<(String, double?)> meters;

  /// The values are the last known ones, drawn neutral.
  final bool isOffline;
  final String? note;

  /// Spoken name of the pencil button, which is shown when [onEdit] is given.
  final String? editLabel;
  final VoidCallback? onEdit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = AppText.footnote.copyWith(
      color: context.colors.textSecondary,
    );
    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s16,
        children: [
          Row(
            spacing: AppSpacing.s12,
            children: [
              StatusIcon(status),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: AppText.headline),
                    if (subtitle case final subtitle?)
                      Text(subtitle, style: secondary),
                  ],
                ),
              ),
              if (onEdit != null)
                AppIconButton(
                  icon: AppIcons.pencil,
                  label: editLabel!,
                  onPressed: onEdit,
                ),
            ],
          ),
          if (meters.isNotEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s16,
              children: [
                for (final (label, percent) in meters)
                  Expanded(
                    child: _LabelledMeter(
                      label: label,
                      percent: percent,
                      level: isOffline ? MeterLevel.offline : null,
                    ),
                  ),
              ],
            ),
          if (note case final note?) Text(note, style: secondary),
        ],
      ),
    );
  }
}

class _LabelledMeter extends StatelessWidget {
  const _LabelledMeter({
    required this.label,
    required this.percent,
    required this.level,
  });

  final String label;
  final double? percent;
  final MeterLevel? level;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The value moves below a label that leaves no room for it.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: AppText.footnote.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            Text(formatPercent(percent), style: AppText.footnoteStrong.tabular),
          ],
        ),
        const SizedBox(height: AppSpacing.s4 + AppSpacing.s4 / 2),
        Meter(percent: percent, level: level),
      ],
    );
  }
}
