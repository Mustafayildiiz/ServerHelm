import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'app_switch.dart';
import 'tappable.dart';

/// `Row/Permission`, for use inside a `ListGroup`: label, state text, switch.
///
/// Without [onTap] the whole row toggles the switch. With it the row opens
/// something (an alert rule, for example) and only the switch toggles.
class PermissionRow extends StatelessWidget {
  const PermissionRow({
    super.key,
    required this.label,
    required this.stateText,
    required this.value,
    required this.onChanged,
    this.onTap,
  });

  final String label;

  /// State in words, for example "İzinli" or "İzin yok".
  final String stateText;
  final bool value;

  /// `null` disables the switch.
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.row),
      child: Padding(
        // The switch brings its own 48 dp of touch area, which leaves 4 of the
        // 8 dp above and below.
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s16,
          vertical: AppSpacing.s4,
        ),
        child: Row(
          spacing: AppSpacing.s12,
          children: [
            Expanded(child: Text(label, style: AppText.body)),
            Text(
              stateText,
              style: AppText.footnote.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            AppSwitch(
              value: value,
              onChanged: onChanged,
              // Otherwise the row merges its label with the switch.
              semanticLabel: onTap == null ? null : label,
            ),
          ],
        ),
      ),
    );

    if (onTap != null) return TappableSurface(onTap: onTap, child: content);
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: content,
      ),
    );
  }
}
