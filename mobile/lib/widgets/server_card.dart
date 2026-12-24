import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'leading_circle.dart';
import 'list_group.dart';
import 'meter.dart';
import 'status_badge.dart';
import 'title_with_badge.dart';

/// `Card/Server`. Shows [note] instead of the meters when it is given (offline
/// server or unfinished pairing).
class ServerCard extends StatelessWidget {
  const ServerCard({
    super.key,
    required this.name,
    this.subtitle,
    required this.badge,
    this.cpuPercent,
    this.ramPercent,
    this.note,
    this.onTap,
  });

  final String name;

  /// Uptime or the time of the last contact, `null` when the agent never reported.
  final String? subtitle;
  final StatusBadge badge;

  /// `null` is shown as "-".
  final double? cpuPercent;
  final double? ramPercent;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s16,
        children: [
          TitleWithBadge(
            leading: const LeadingCircle.icon(AppIcons.hardDrives),
            badge: badge,
            badgeLabel: badge.label,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppText.headline),
                if (subtitle case final subtitle?)
                  Text(
                    subtitle,
                    style: AppText.footnote.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (note case final note?)
            _Note(note)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s16,
              children: [
                Expanded(
                  child: _Gauge(label: Strings.cpu, percent: cpuPercent),
                ),
                Expanded(
                  child: _Gauge(label: Strings.ram, percent: ramPercent),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({required this.label, required this.percent});

  final String label;
  final double? percent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppText.footnote.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
            Text(formatPercent(percent), style: AppText.footnoteStrong),
          ],
        ),
        Meter(percent: percent),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s12),
      decoration: BoxDecoration(
        color: colors.neutralBg,
        borderRadius: AppRadii.r12,
      ),
      child: Row(
        spacing: AppSpacing.s8,
        children: [
          Icon(
            AppIcons.wifiSlash,
            size: AppSizes.iconSmall,
            color: colors.neutral,
          ),
          Expanded(child: Text(text, style: AppText.footnote)),
        ],
      ),
    );
  }
}
