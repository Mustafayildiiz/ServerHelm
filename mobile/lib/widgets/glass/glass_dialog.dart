import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../app_button.dart';
import '../keyboard_space.dart';
import '../title_with_badge.dart';
import 'glass_route.dart';
import 'glass_surface.dart';

/// Asks for confirmation. Returns true only when the action button was pressed.
///
/// [content] goes between the text and the buttons, for example a field that
/// has to be filled in first; [confirmEnabled] then unlocks the action button.
Future<bool> showGlassDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool danger = true,
  Widget? content,
  ValueListenable<bool>? confirmEnabled,
}) async {
  final confirmed = await showGlassLayer<bool>(
    context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: AboveKeyboard(
          child: Center(
            child: GlassDialog(
              title: title,
              message: message,
              confirmLabel: confirmLabel,
              danger: danger,
              content: content,
              confirmEnabled: confirmEnabled,
              onCancel: () => Navigator.of(context).pop(false),
              onConfirm: () => Navigator.of(context).pop(true),
            ),
          ),
        ),
      ),
    ),
  );
  return confirmed ?? false;
}

/// `Glass/Dialog`. Use [showGlassDialog] to open it.
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.title,
    this.message,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
    this.danger = true,
    this.content,
    this.confirmEnabled,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final bool danger;
  final Widget? content;
  final ValueListenable<bool>? confirmEnabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: SizedBox(
        width: AppSizes.dialogWidth,
        child: FloatingSurface(
          color: context.colors.surface,
          shadow: AppShadows.dialog(context.colors),
          borderRadius: AppRadii.r24,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s16,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppText.title),
                ),
                if (message case final message?)
                  Text(
                    message,
                    style: AppText.body.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ?content,
                _buttons(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Two equal buttons. "Yeniden başlat" does not fit into half of the dialog,
  /// so with a long label they are stacked, the action first.
  Widget _buttons(BuildContext context) {
    final cancel = AppButton.secondary(
      label: Strings.cancel,
      onPressed: onCancel,
    );
    final confirm = ValueListenableBuilder(
      valueListenable: confirmEnabled ?? const AlwaysStoppedAnimation(true),
      builder: (context, enabled, _) => AppButton(
        label: confirmLabel,
        variant: danger ? AppButtonVariant.danger : AppButtonVariant.primary,
        onPressed: enabled ? onConfirm : null,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final labelWidth =
            (constraints.maxWidth - AppSpacing.s12) / 2 - 2 * AppSpacing.s24;
        final fits = [Strings.cancel, confirmLabel].every(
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
            : Column(spacing: AppSpacing.s12, children: [confirm, cancel]);
      },
    );
  }
}
