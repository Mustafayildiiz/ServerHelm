import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'alert_row.dart';
import 'tappable.dart';

/// `Row/Setting`, for use inside a `ListGroup`. The chevron is shown when the
/// row can be tapped; without [onTap] it is a plain "label: value" line.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    this.icon,
    required this.label,
    this.value,
    this.description,
    this.danger = false,
    this.isLocked = false,
    this.onTap,
  });

  final IconData? icon;
  final String label;
  final String? value;

  /// Below the label.
  final String? description;

  /// Draws icon and label in `status/error`, for example "Sunucuyu sil".
  final bool danger;

  /// Shows a lock: the user may not change it. [value] says why.
  final bool isLocked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TappableSurface(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.row),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            // Zero at the design size; keeps wrapped text off the separator.
            vertical: AppSpacing.s4,
          ),
          child: Row(
            spacing: AppSpacing.s12,
            children: [
              if (icon case final icon?)
                Icon(icon, color: danger ? colors.error : colors.textSecondary),
              // The value moves below a label that leaves no room for it.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.s12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: AppText.body.copyWith(
                            color: danger ? colors.error : null,
                          ),
                        ),
                        if (description case final description?)
                          Text(
                            description,
                            style: AppText.footnote.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    if (value case final value?)
                      Text(
                        value,
                        style: AppText.footnote.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (isLocked)
                const RowLock()
              else if (onTap != null)
                const RowCaret(),
            ],
          ),
        ),
      ),
    );
  }
}
