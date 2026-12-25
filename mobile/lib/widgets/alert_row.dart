import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'list_group.dart';
import 'status_badge.dart';

/// `Row/Alert`. The chevron is shown when the row can be opened.
class AlertRow extends StatelessWidget {
  const AlertRow({
    super.key,
    required this.kind,
    required this.severity,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.actions = const [],
  });

  /// [StatusKind.warning], [StatusKind.error], or [StatusKind.success] for a
  /// resolved alert.
  final StatusKind kind;

  /// What a screen reader says for the icon.
  final String severity;
  final String title;

  /// Server and time, for example "Ev Sunucusu, 4 dk önce".
  final String subtitle;
  final VoidCallback? onTap;

  /// "Onayla" and "Çöz": below the row and sharing the width in portrait, inside the
  /// row on the right in landscape.
  final List<Widget> actions;

  static const double _actionWidth = 96;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final inRow = MediaQuery.orientationOf(context) == Orientation.landscape;
    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s12,
        children: [
          Row(
            spacing: AppSpacing.s12,
            children: [
              StatusIcon(StatusBadge(kind: kind, label: severity)),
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
              if (inRow && actions.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.s8,
                  children: [
                    for (final action in actions)
                      SizedBox(width: _actionWidth, child: action),
                  ],
                ),
              if (onTap != null) const RowCaret(),
            ],
          ),
          if (!inRow && actions.isNotEmpty)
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
    color: context.colors.textTertiary,
  );
}
