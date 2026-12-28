import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_button.dart';
import 'title_with_badge.dart';

/// [cancelLabel], usually "Vazgeç", and the action that is confirmed, as two equal buttons. "Yeniden başlat" does
/// not fit into half of a dialog, so with a long label they are stacked, the action
/// first.
class ConfirmButtons extends StatelessWidget {
  const ConfirmButtons({
    super.key,
    required this.label,
    this.cancelLabel = Strings.cancel,
    required this.danger,
    this.enabled,
    required this.onCancel,
    required this.onConfirm,
  });

  /// Of the action.
  final String label;
  final String cancelLabel;
  final bool danger;

  /// Whether the action can be pressed. By default it always can.
  final ValueListenable<bool>? enabled;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final cancel = AppButton.secondary(label: cancelLabel, onPressed: onCancel);
    final confirm = ValueListenableBuilder(
      valueListenable: enabled ?? const AlwaysStoppedAnimation(true),
      builder: (context, enabled, _) => AppButton(
        label: label,
        variant: danger ? AppButtonVariant.danger : AppButtonVariant.primary,
        onPressed: enabled ? onConfirm : null,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final labelWidth =
            (constraints.maxWidth - AppSpacing.s12) / 2 - 2 * AppSpacing.s24;
        final fits = [cancelLabel, label].every(
          (label) =>
              measureTextWidth(context, label, AppText.button) <= labelWidth,
        );
        return fits
            ? Row(
                spacing: AppSpacing.s12,
                children: [
                  Expanded(child: cancel),
                  Expanded(child: confirm),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.s12,
                children: [confirm, cancel],
              );
      },
    );
  }
}
