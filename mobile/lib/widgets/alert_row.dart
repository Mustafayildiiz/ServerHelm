import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'leading_circle.dart';
import 'list_group.dart';
import 'status_badge.dart';

/// `Row/Alert`. The chevron is shown when the row can be opened.
class AlertRow extends StatelessWidget {
  const AlertRow({
    super.key,
    required this.kind,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.actions = const [],
  });

  /// [StatusKind.warning], [StatusKind.error], or [StatusKind.success] for a
  /// resolved alert.
  final StatusKind kind;
  final String title;

  /// Severity, server and time, for example "Uyarı · Ev Sunucusu · 4 dk önce".
  final String subtitle;
  final VoidCallback? onTap;

  /// Buttons below the row, sharing the width equally.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s12,
        children: [
          Row(
            spacing: AppSpacing.s12,
            children: [
              LeadingCircle.icon(
                kind.icon,
                color: kind.color(colors),
                background: kind.background(colors),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.bodyStrong),
                    Text(
                      subtitle,
                      style: AppText.footnote.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) const RowCaret(),
            ],
          ),
          if (actions.isNotEmpty)
            Row(
              spacing: AppSpacing.s12,
              children: [for (final action in actions) Expanded(child: action)],
            ),
        ],
      ),
    );
  }
}

/// Chevron at the end of a row that opens something.
class RowCaret extends StatelessWidget {
  const RowCaret({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    AppIcons.caretRight,
    size: AppSizes.iconCaret,
    color: context.colors.textSecondary,
  );
}
