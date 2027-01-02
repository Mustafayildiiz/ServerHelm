import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'alert_row.dart';
import 'app_switch.dart';

/// `Row/Toggle`, for use inside a `ListGroup`: label, optional description and a
/// switch. The whole row toggles it.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.label,
    this.description,
    required this.value,
    required this.onChanged,
    this.start = AppSpacing.s16,
  }) : _isLocked = false;

  /// With a lock instead of the switch. [description] says why.
  const ToggleRow.locked({super.key, required this.label, this.description})
    : value = false,
      onChanged = null,
      start = AppSpacing.s16,
      _isLocked = true;

  final String label;
  final String? description;
  final bool value;

  /// `null` disables the row.
  final ValueChanged<bool>? onChanged;

  /// Space before the label. None behind the handle of a `ReorderRow`.
  final double start;
  final bool _isLocked;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.row),
          child: Padding(
            padding: EdgeInsets.only(left: start, right: AppSpacing.s16),
            child: Row(
              spacing: AppSpacing.s12,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.s12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: AppText.body),
                        if (description case final description?)
                          Text(
                            description,
                            style: AppText.footnote.copyWith(
                              color: context.colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_isLocked)
                  const RowLock()
                else
                  AppSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
