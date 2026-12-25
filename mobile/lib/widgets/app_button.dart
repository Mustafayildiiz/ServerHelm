import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

enum AppButtonVariant {
  primary,
  secondary,

  /// A dangerous button on a page or a sheet.
  quietDanger,

  /// The filled one belongs to confirmation dialogs only.
  danger,
}

/// `Button`. Fills the available width unless [expand] is false.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.busy = false,
    this.expand = true,
    this.oneLine = false,
  });

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.expand = true,
    this.oneLine = false,
  }) : variant = AppButtonVariant.secondary;

  /// For pages and sheets, see [AppButtonVariant.quietDanger].
  const AppButton.quietDanger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.expand = true,
    this.oneLine = false,
  }) : variant = AppButtonVariant.quietDanger;

  final String label;

  /// `null` shows the disabled style.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;

  /// Shows a spinner instead of the label, keeps the size and ignores taps.
  final bool busy;
  final bool expand;

  /// Makes a label that does not fit smaller instead of breaking it. For places with a
  /// fixed height.
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Text(label, textAlign: TextAlign.center);
    final (background, foreground) = switch (variant) {
      AppButtonVariant.primary => (colors.accent, colors.onAccent),
      AppButtonVariant.secondary => (colors.raised, colors.textPrimary),
      AppButtonVariant.quietDanger => (colors.raised, colors.error),
      AppButtonVariant.danger => (colors.error, colors.onAccent),
    };

    Widget child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpacing.s8,
      children: [
        if (icon case final icon?) Icon(icon, size: AppSizes.icon),
        Flexible(
          child: oneLine ? FittedBox(fit: BoxFit.scaleDown, child: text) : text,
        ),
      ],
    );
    if (busy) {
      child = Stack(
        alignment: Alignment.center,
        children: [
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            maintainSemantics: true,
            child: child,
          ),
          SizedBox.square(
            dimension: AppSizes.spinner,
            child: CircularProgressIndicator(
              strokeWidth: AppSizes.spinnerStroke,
              color: foreground,
            ),
          ),
        ],
      );
    }

    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: busy ? background : colors.raised,
        disabledForegroundColor: busy ? foreground : colors.textTertiary,
        overlayColor: foreground,
        textStyle: AppText.button,
        elevation: 0,
        minimumSize: Size(
          expand ? double.infinity : AppSizes.button,
          AppSizes.button,
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s24,
          vertical: AppSpacing.s12,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.r12),
      ),
      child: child,
    );
  }
}
