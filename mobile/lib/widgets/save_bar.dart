import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../core/wait.dart';
import 'app_button.dart';
import 'submit_button.dart';

/// `Bar/Save`: the number of unsaved changes with "Vazgeç" and "Kaydet", at the lower
/// edge of the screen. See `AppPage.saveBar`.
class SaveBar extends StatelessWidget {
  const SaveBar({
    super.key,
    required this.changes,
    required this.onDiscard,
    required this.onSave,
    this.busy = false,
    this.wait,
  }) : submitLabel = null;

  /// Only one button, as wide as the bar. Closed without [onSubmit].
  const SaveBar.submit({
    super.key,
    required String label,
    required VoidCallback? onSubmit,
    this.busy = false,
  }) : submitLabel = label,
       onSave = onSubmit,
       onDiscard = null,
       changes = 0,
       wait = null;

  final int changes;
  final VoidCallback? onDiscard;
  final VoidCallback? onSave;
  final String? submitLabel;
  final bool busy;

  /// Keeps "Kaydet" closed, with a countdown.
  final Wait? wait;

  /// Height including the system bar below.
  static double heightOf(BuildContext context) =>
      MediaQuery.viewPaddingOf(context).bottom +
      AppSpacing.s12 +
      math.max(
        AppSizes.button,
        MediaQuery.textScalerOf(context).scale(AppText.button.fontSize!) *
                AppText.button.height! +
            2 * AppSpacing.s12,
      ) +
      AppSpacing.s16;

  @override
  Widget build(BuildContext context) {
    final save = SubmitButton(
      label: submitLabel ?? Strings.save,
      busy: busy,
      wait: wait,
      expand: submitLabel != null,
      oneLine: true,
      onPressed: onSave,
    );
    return Material(
      color: context.colors.surface,
      borderRadius: AppRadii.r24Top,
      child: Container(
        height: heightOf(context),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s12,
          AppSpacing.s16,
          AppSpacing.s16 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: submitLabel != null
            ? save
            : Row(
                spacing: AppSpacing.s12,
                children: [
                  // The countdown takes the place of the number.
                  if (wait == null)
                    Expanded(
                      // Smaller before it breaks: the bar has room for one line.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          Strings.changes(changes),
                          style: AppText.footnote.copyWith(
                            color: context.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  AppButton.secondary(
                    label: Strings.cancel,
                    expand: false,
                    oneLine: true,
                    onPressed: busy ? null : onDiscard,
                  ),
                  wait == null ? save : Expanded(child: save),
                ],
              ),
      ),
    );
  }
}
