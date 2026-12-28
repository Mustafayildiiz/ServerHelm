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

  /// "Onayla" and "Çöz": below the card and sharing the width in portrait, inside the
  /// card on the right in landscape, when it is wide enough.
  final List<Widget> actions;

  static const double _actionWidth = 96;

  /// Title and subtitle stay readable with this much space.
  static const double _textWidth = 160;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty ||
        MediaQuery.orientationOf(context) == Orientation.portrait) {
      return _build(context, actionWidth: null);
    }
    // Larger text needs wider buttons too.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final actionWidth = _actionWidth * (scale < 1 ? 1 : scale);
    final needed =
        2 * AppSpacing.s16 +
        AppSizes.statusIcon +
        AppSpacing.s12 +
        _textWidth * scale +
        actions.length * (actionWidth + AppSpacing.s12) +
        (onTap == null ? 0 : AppSpacing.s12 + AppSizes.iconCaret);
    return LayoutBuilder(
      builder: (context, constraints) => _build(
        context,
        actionWidth: constraints.maxWidth < needed ? null : actionWidth,
      ),
    );
  }

  /// [actionWidth] is `null` when the actions are below the card.
  Widget _build(BuildContext context, {required double? actionWidth}) {
    final colors = context.colors;
    final beside = actionWidth != null && actions.isNotEmpty;
    final card = SurfaceCard(
      onTap: onTap,
      padding: beside
          ? const EdgeInsets.all(AppSpacing.s16).copyWith(right: AppSpacing.s12)
          : const EdgeInsets.all(AppSpacing.s16),
      child: Row(
        spacing: AppSpacing.s12,
        children: [
          StatusIcon(StatusBadge(kind: kind, label: severity)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppText.bodyStrong),
                Text(
                  subtitle,
                  style: AppText.footnote.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          if (onTap != null) const RowCaret(),
          if (beside)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s8,
              children: [
                for (final action in actions)
                  SizedBox(width: actionWidth, child: action),
              ],
            ),
        ],
      ),
    );
    if (beside || actions.isEmpty) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s8,
      children: [
        card,
        Row(
          spacing: AppSpacing.s12,
          children: [for (final action in actions) Expanded(child: action)],
        ),
      ],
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

/// The same place in a row that the user may not change.
class RowLock extends StatelessWidget {
  const RowLock({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    AppIcons.lock,
    size: AppSizes.iconCaret,
    color: context.colors.textTertiary,
  );
}
